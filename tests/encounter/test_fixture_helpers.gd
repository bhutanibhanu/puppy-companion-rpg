## encounter-emma-cooper T25: the fixture's budgeted-await helper (EncounterFixture.run_budgeted, which
## go_to is built on). A stalled coroutine must FAIL the calling test after the budget instead of
## hanging until the suite alarm. The timeout branch is exercised through the `on_timeout` hook, so the
## suite itself does not fail.
extends "res://tests/test_case.gd"

const EncounterFixture := preload("res://tests/encounter/encounter_fixture.gd")


func test_a_stalled_coroutine_times_out_reports_and_returns_false() -> void:
	var stop: Dictionary = {"now": false}
	var reported: Array[String] = []
	var stall: Callable = func() -> bool:
		while not stop["now"]:
			await (Engine.get_main_loop() as SceneTree).process_frame
		return true
	var start: int = Time.get_ticks_msec()
	var ok: bool = await EncounterFixture.run_budgeted(self, stall, 0.2, "stalled work",
			func(label: String) -> void: reported.append(label))
	var took: int = Time.get_ticks_msec() - start
	stop["now"] = true  # let the abandoned coroutine finish
	await EncounterFixture.wait_frames(self, 2)
	assert_false(ok, "the helper returned false")
	assert_eq(reported, ["stalled work"] as Array[String], "it reported through the hook, once")
	assert_true(took < 2000, "it gave up after the budget, not later (%d ms)" % took)


func test_a_finished_coroutine_returns_its_own_result_without_reporting() -> void:
	var reported: Array[String] = []
	var hook: Callable = func(label: String) -> void: reported.append(label)
	var yes: Callable = func() -> bool:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return true
	var no: Callable = func() -> bool:
		await (Engine.get_main_loop() as SceneTree).process_frame
		return false
	assert_true(await EncounterFixture.run_budgeted(self, yes, 2.0, "yes", hook), "true comes back as true")
	assert_false(await EncounterFixture.run_budgeted(self, no, 2.0, "no", hook), "a real false comes back as false")
	assert_eq(reported, [] as Array[String], "no timeout was reported")

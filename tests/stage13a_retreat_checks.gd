extends Resource

const State = preload("res://run/run_state.gd")
const SupplyChecks = preload("res://tests/stage13a_supply_checks.gd")
const Rations = preload("res://run/run_ration_model.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Plain = preload("res://run/battle_result_data.gd")
var suite: Variant
var screen: Variant


func run(test_suite: Variant) -> void:
	suite = test_suite
	for phase: int in State.RunPhase.values():
		var state := SupplyChecks.new().after_first(42)
		state.run_phase = phase
		var before: Dictionary = state.export_data()
		if phase == State.RunPhase.ROUTE_SELECTION:
			suite.check(state.retreat() and state.run_outcome == "RETREATED" and state.supply.export_data() == before.supply_state and state.party_member_history == before.party_members, "Safe retreat retains resources and every member")
			var finished: Dictionary = state.export_data()
			suite.check(not state.retreat() and not state.select_route_node("L1_N1") and not state.transition_to(State.RunPhase.ABANDONED) and state.export_data() == finished, "RETREATED is terminal, idempotent and distinct from ABANDONED")
		else: suite.check(not state.retreat() and state.export_data() == before, "Unsafe workflow phase rejects retreat: " + str(phase))
	var pending := SupplyChecks.new().after_first(43)
	pending.supply.food = 0
	var ration := Rations.new(pending)
	ration.begin("L1_N1")
	suite.check(not pending.retreat(), "Pending ration allocation blocks state retreat")
	ration.cancel()
	suite.check(pending.retreat(), "Cancelling the transaction restores safe retreat")
	await actual_retreat(false)
	await actual_retreat(true)
	suite.ecosystem_observations["retreat"] = {"controlled_run_e": true, "cancel_confirm_duplicate": true, "single_survivor_food_cost": 1, "natural_play_samples": 0}


func actual_retreat(with_death: bool) -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	screen = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	await frames()
	await suite.capture("13a-new-run-setup")
	suite.check(screen.start_run(42, Helpers.new().members()), "Run E starts a real V3 Run")
	screen.select_route_node("L0_N0")
	screen.battle.enemy_turn_delay = 60.0
	await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Retreat fixture Battle presentation settles")
	suite.check(not screen.request_retreat(), "Retreat is unavailable during Battle and enemy actions")
	if with_death:
		screen.battle.player_units[0].take_damage(screen.battle.player_units[0].hp)
		await screen.battle.presentation.drain()
	screen.battle.debug_clear_battle()
	await wait_until(func() -> bool: return screen.battle == null, "Retreat fixture Battle releases")
	suite.check(not screen.request_retreat(), "Unresolved Skill Reward blocks retreat")
	screen.skip_reward()
	screen.begin_route_selection()
	var food_before: int = screen.run_state.supply.food
	screen.select_route_node("L1_N0")
	await wait_until(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Camp route transition settles")
	suite.check(not screen.request_retreat() and screen.run_state.supply.food == food_before - (1 if with_death else 2), "Camp blocks retreat and movement charges only current living members")
	screen.choose_rest_option("FORAGE")
	screen.finish_utility_node()
	await frames()
	suite.check(screen.show_squad_overview(), "Retreat fixture opens the real squad overview")
	await suite.capture("13a-single-survivor-squad" if with_death else "13a-retreat-squad")
	screen.squad_overview.hide()
	var before: Dictionary = screen.summary_data()
	await click(screen.retreat_button)
	suite.check(screen._retreat_pending and not screen.select_route_node("L2_N0") and not screen.request_abandon(), "Retreat popup blocks competing route and abandon actions")
	await suite.capture("13a-retreat-confirmation")
	await dialog_click(screen.retreat_confirmation.get_cancel_button())
	suite.check(not screen._retreat_pending and screen.summary_data() == before, "Actual retreat cancellation preserves the full run snapshot")
	await click(screen.retreat_button)
	await dialog_click(screen.retreat_confirmation.get_ok_button())
	suite.check(screen.run_state.run_outcome == "RETREATED" and screen.result_ui.visible and screen.battle == null, "Actual double confirmation produces terminal RETREATED summary")
	suite.check(Plain.is_plain(screen.summary_data()), "Retreat summary is entirely plain data")
	suite.check(not screen.confirm_retreat(), "Retreat confirmation cannot be repeated")
	var text: String = screen.result_ui.summary_label.text
	suite.check(text.contains("RETREATED") and text.contains("V3") and text.contains("生存资源") and text.contains("Camp") and text.contains("Event 历史") and text.contains("Shop 历史") and text.contains("饥饿") and text.contains("逐层配给"), "Summary contains outcome, map, resources, room history and member hunger")
	if with_death: suite.check(screen.run_state.death_history.size() == 1 and screen.run_state.living_members().size() == 1 and text.contains("阵亡 1"), "Retreat retains the dead member and the surviving member separately")
	await suite.capture("13a-retreat-summary-death" if with_death else "13a-retreat-summary")
	screen.result_ui.scroll.scroll_vertical = 900
	await frames()
	await suite.capture("13a-retreat-summary-history")
	screen.result_ui.scroll.scroll_vertical = 1700
	await frames()
	await suite.capture("13a-retreat-summary-members")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	suite.write_json_11bc("controlled-run-e-" + ("death-" if with_death else "") + mode + ".json", screen.summary_data())
	suite.check(screen.restart_same_seed() and screen.run_state.run_outcome == "IN_PROGRESS" and screen.run_state.supply.food == 12 and screen.run_state.party_members.size() == 2 and screen.run_state.death_history.is_empty(), "Retreated run restarts with fresh supply and two healthy initial dogs")


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func click(button: Button) -> void:
	await frames()
	suite.check(button.is_visible_in_tree() and not button.disabled, "Retreat real input targets a visible enabled button")
	await suite.click_at(button.get_global_rect().get_center())


func dialog_click(button: Button) -> void:
	await frames()
	await suite.click_at(Vector2(screen.retreat_confirmation.position) + button.get_global_rect().get_center())
	await frames()


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

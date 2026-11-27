extends Resource

const SupplyChecks = preload("res://tests/stage13a_supply_checks.gd")
const State = preload("res://run/run_state.gd")
const Rest = preload("res://run/run_rest_model.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Config = preload("res://run/run_survival_config.gd")
var suite: Variant


func run(test_suite: Variant) -> void:
	suite = test_suite
	for seed_value: int in 100:
		var state: State = SupplyChecks.new().after_first(seed_value, 2, 0)
		suite.check(state.select_route_node("L1_N0"), "Camp enters through a legal food-paying edge: " + str(seed_value))
		var target: Member = state.living_members()[0]
		target.current_hp = 1
		target.current_stress = Config.MAX_STRESS
		target.hunger = 2
		var other := state.living_members()[1].export_data()
		var model := Rest.new(state)
		suite.check(model.begin_node() and model.get_options().size() == 3 and model.get_options()[2].id == Rest.FORAGE and model.select_member(target.run_member_id), "V3 Camp reuses Rest with three one-shot actions: " + str(seed_value))
		var before := state.export_data()
		suite.check(model.select_member(state.living_members()[1].run_member_id) and model.select_member(target.run_member_id) and model.begin_node() and state.export_data() == before, "Changing Camp recipient and reopening never applies an action: " + str(seed_value))
		var option: String = [Rest.HEAL_SINGLE, Rest.STRESS_SINGLE, Rest.FORAGE][seed_value % 3]
		suite.check(model.choose_option(option), "Camp selected action commits: " + str(seed_value))
		var change := model.last_change
		suite.check(target.current_hp == (mini(target.stats_snapshot.max_hp, 1 + ceili(target.stats_snapshot.max_hp * Config.HEAL_FRACTION)) if option == Rest.HEAL_SINGLE else 1) and target.current_stress == (Config.MAX_STRESS - Config.CALM_STRESS if option == Rest.STRESS_SINGLE else Config.MAX_STRESS) and target.hunger == 2 and state.supply.food == int(before.supply_state.food) + (Config.CAMP_FOOD if option == Rest.FORAGE else 0) and state.living_members()[1].export_data() == other, "Camp grants exactly the chosen effect, capped and isolated: " + str(seed_value))
		var after := state.export_data()
		var rebuilt := Rest.new(state)
		suite.check(not model.choose_option(option) and not model.skip() and rebuilt.begin_node() and rebuilt.resolved and rebuilt.last_change == change and not rebuilt.choose_option(Rest.FORAGE) and state.export_data() == after, "Camp cannot pay twice after repeated calls or model recreation: " + str(seed_value))
		suite.check(state.complete_route_node(change) and state.transition_to(State.RunPhase.ROUTE_SELECTION) and state.select_route_node("L2_N0") and not model.begin_node(), "Camp completes and advances to the next connected Battle: " + str(seed_value))
		if seed_value % 10 == 0: await suite.process_frame
	var dead: State = SupplyChecks.new().after_first(150, 4, 0)
	dead.select_route_node("L1_N0")
	dead.party_members[2].current_hp = 0
	dead.party_members[2].is_alive = false
	dead.party_members[3].is_active = false
	dead.party_members[3].departure_reason = "DISMISSED"
	var model := Rest.new(dead)
	model.begin_node()
	suite.check(not model.select_member("RUN_DOG_3") and not model.select_member("RUN_DOG_4") and model.select_member("RUN_DOG_1") and model.get_options()[0].disabled and model.get_options()[1].disabled and not model.choose_option(Rest.GROUP), "Camp rejects dead/dismissed targets, full HP/zero stress and legacy group action")
	await actual_camps()
	suite.ecosystem_observations["camp"] = {"controlled_entries_exits": 100, "real_actions": ["HEAL_SINGLE", "STRESS_SINGLE", "FORAGE"], "debug_assisted": true}


func actual_camps() -> void:
	for option: String in [Rest.HEAL_SINGLE, Rest.STRESS_SINGLE, Rest.FORAGE]:
		if is_instance_valid(suite.run_screen):
			suite.run_screen.shutdown()
			suite.run_screen.free()
		var screen: Variant = RunScene.instantiate()
		suite.run_screen = screen
		suite.root.add_child(screen)
		suite.current_scene = screen
		await frames()
		suite.check(screen.start_run(70, Helpers.new().members()) and screen.select_route_node("L0_N0"), "Actual Camp fixture starts through normal controller")
		screen.battle.enemy_turn_delay = 60.0
		await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Camp fixture Battle presentation drains")
		screen.battle.debug_clear_battle()
		await wait_until(func() -> bool: return screen.battle == null, "Camp fixture Battle releases")
		screen.skip_reward()
		screen.begin_route_selection()
		screen.run_state.party_members[0].current_hp = 1
		screen.run_state.party_members[0].current_stress = 5
		screen.run_state.node_history.back().details["controlled_camp_fixture"] = "INJURED_STRESSED_TARGET"
		await click(screen.route_ui.node_buttons["L1_N0"])
		await wait_until(func() -> bool: return screen.route_ui.active_tween_count() == 0 and screen.route_ui.active_proxy_count() == 0, "Camp route transition settles before screenshot")
		await suite.capture("13a-camp-" + option.to_lower() + "-options")
		await click(screen.node_ui.member_buttons["RUN_DOG_1"])
		var before: Dictionary = screen.run_state.export_data()
		for button: Button in screen.node_ui.choice_buttons:
			if button.get_meta("choice_id") == option:
				await click(button)
				break
		suite.check(screen.rest_model.resolved and screen.run_state.rest_history.size() == 1, "Real Camp input commits one action")
		if option == Rest.FORAGE:
			suite.check(screen.run_state.supply.food == int(before.supply_state.food) + Config.CAMP_FOOD and screen.run_state.party_member_history == before.party_members, "Real forage adds food without member recovery")
		await suite.capture("13a-camp-" + option.to_lower() + "-result")
		await click(screen.node_ui.next_button)
		suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.completed_node_ids == ["L0_N0", "L1_N0"] and not screen.choose_rest_option(option), "Camp returns to its persistent map without repeat reward")
		await suite.capture("13a-map-after-camp-" + option.to_lower())


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func click(button: Button) -> void:
	await frames()
	suite.check(button.is_visible_in_tree() and not button.disabled, "Camp actual input uses a visible enabled button")
	await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

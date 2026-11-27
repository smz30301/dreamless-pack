extends Resource

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const Rations = preload("res://run/run_ration_model.gd")
const Persistence = preload("res://run/run_persistence.gd")
const Plain = preload("res://run/battle_result_data.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Config = preload("res://run/run_survival_config.gd")

var suite: Variant


func after_first(seed_value: int, count: int = 2, lane: int = 1) -> State:
	var state := State.new(seed_value)
	state.party_members = Helpers.new().members()
	state.initialize_route_graph()
	state.transition_to(State.RunPhase.READY)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	state.select_route_node("L0_N%d" % lane)
	finish_battle(state)
	for number: int in range(3, count + 1): state.party_members.append(Member.create_for_setup("RUN_DOG_%d" % number, "DOG_A", ["mark_prey", "backstab"]))
	return state


func finish_battle(state: State) -> void:
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	apply_victory(state)
	state.complete_route_node({"fixture": "CONTROLLED_MODEL_PROGRESSION"})
	if state.has_skill_reward():
		state.transition_to(State.RunPhase.SKILL_REWARD)
		state.transition_to(State.RunPhase.ROUTE_SELECTION)
	else: state.transition_to(State.RunPhase.RUN_VICTORY)


func apply_victory(state: State) -> void:
	var members: Array[Dictionary] = []
	for member: Member in state.living_members(): members.append(member.export_data())
	var result := {"result_type": "VICTORY", "encounter_id": state.current_encounter_id(), "round_count": 1,
		"party_states": members, "surviving_party_states": members.duplicate(true), "dead_run_member_ids": [], "combat_diagnostics_snapshot": {}, "configuration_error": "", "fixture": "CONTROLLED_RESULT_CONTRACT"}
	var error := Persistence.apply_result(state, result)
	if not error.is_empty(): push_error(error)


func run(test_suite: Variant) -> void:
	suite = test_suite
	for seed_value: int in 1000:
		var count := 2 + seed_value % 3
		var state := after_first(seed_value, count)
		suite.check(state.supply.food == 14 and state.supply.currency == 3 and state.supply.food_consumed_total == 0 and state.supply.movement_history[0].required == 0, "START is free and validated Battle victory grants one income: " + str(seed_value))
		var stock := seed_value % 6
		state.supply.food = stock
		for member: Member in state.living_members():
			member.hunger = 2
			member.current_stress = 5
		var before := state.export_data()
		suite.check(not state.supply.grant("VICTORY:L0_N1", "BATTLE_VICTORY", 2, 3) and state.export_data() == before, "A victory receipt cannot grant its income twice: " + str(seed_value))
		suite.check(not state.select_route_node("L2_N1") and state.export_data() == before, "Illegal movement never consumes resources: " + str(seed_value))
		var model := Rations.new(state)
		if stock < count:
			suite.check(not state.select_route_node("L1_N1") and state.export_data() == before and model.begin("L1_N1"), "Shortage cannot bypass ration allocation: " + str(seed_value))
			suite.check(not model.toggle_member("UNKNOWN") and model.cancel() and state.export_data() == before and model.begin("L1_N1"), "Cancelling rations leaves all business data unchanged: " + str(seed_value))
			for index: int in stock: model.toggle_member(state.active_party_member_ids[index])
			suite.check((stock == 0 or not model.toggle_member(state.active_party_member_ids[stock])) and model.can_confirm() and model.confirm(), "Exact available rations commit once: " + str(seed_value))
		else:
			suite.check(not model.begin("L1_N1") and state.select_route_node("L1_N1"), "Sufficient food automatically feeds every living active member: " + str(seed_value))
		var payment: Dictionary = state.supply.movement_history.back()
		suite.check(state.supply.food == maxi(0, stock - count) and state.supply.food_consumed_total == mini(stock, count) and state.supply.shortage_count == (1 if stock < count else 0) and Plain.is_plain(state.export_data()), "Resource totals and plain receipt match the legal edge: " + str(seed_value))
		for index: int in count:
			var member: Member = state.living_members()[index]
			var fed: bool = index < stock
			suite.check(member.current_hp == member.stats_snapshot.max_hp and member.is_alive and member.hunger == (1 if fed else 3) and member.current_stress == (5 if fed else Config.MAX_STRESS), "Feeding and hunger change only hunger/stress with the original cap: %d/%d" % [seed_value, index])
		var after := state.export_data()
		suite.check(not state.select_route_node("L1_N1") and not model.confirm() and state.export_data() == after and payment.from_node_id == "L0_N1", "Repeated movement and ration confirmation cannot charge again: " + str(seed_value))
		if seed_value % 25 == 0: await suite.process_frame
	var excluded := after_first(1002, 4)
	excluded.party_members[2].is_active = false
	excluded.party_members[2].departure_reason = "DISMISSED"
	excluded.party_members[3].current_hp = 0
	excluded.party_members[3].is_alive = false
	var original: Array[Dictionary] = [excluded.party_members[2].export_data(), excluded.party_members[3].export_data()]
	suite.check(excluded.select_route_node("L1_N1") and excluded.supply.food == 12 and excluded.supply.movement_history.back().required == 2 and excluded.party_members[2].export_data() == original[0] and excluded.party_members[3].export_data() == original[1], "Dead and dismissed historical members never receive or consume food")
	var duplicate := after_first(1003)
	duplicate.supply.food = 1
	var duplicate_before := duplicate.export_data()
	var ids: Array[String] = ["RUN_DOG_1", "RUN_DOG_1"]
	suite.check(not duplicate.select_route_node_with_rations("L1_N1", ids) and duplicate.export_data() == duplicate_before, "Duplicate recipients reject the whole transaction")
	var stale := Rations.new(duplicate)
	stale.begin("L1_N1")
	stale.toggle_member("RUN_DOG_1")
	duplicate.party_members[0].current_stress = 1
	var stale_before := duplicate.export_data()
	suite.check(not stale.confirm() and duplicate.export_data() == stale_before, "A changed pending roster snapshot rejects atomically")
	await real_shortage()
	suite.ecosystem_observations["supply"] = {"resource_seeds": 1000, "stock_range": [0, 5], "squad_sizes": [2, 3, 4], "controlled_fixture": true, "stress_cap": Config.MAX_STRESS}


func real_shortage() -> void:
	var helper := Helpers.new()
	helper.suite = suite
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	var screen: Variant = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	await suite.process_frame
	suite.check(screen.start_run(42, helper.members()), "Controlled Run D starts through actual RunController")
	suite.check(screen.select_route_node("L0_N1"), "Run D first actual Battle opens without food cost")
	screen.battle.enemy_turn_delay = 60.0
	await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Run D presentation drains")
	suite.check(screen.battle.debug_clear_battle(), "Run D uses honest debug clear")
	await wait_until(func() -> bool: return screen.battle == null, "Run D Battle releases")
	suite.check(screen.run_state.supply.food == 14 and screen.run_state.supply.currency == 3, "Actual Battle victory grants configured food and currency")
	screen.skip_reward()
	screen.begin_route_selection()
	screen.run_state.supply.food = 1
	screen.run_state.node_history.back().details["controlled_food_fixture"] = "ONE_FOOD_FOR_SHORTAGE_UI"
	screen.run_state.node_history.back().details["controlled_food_override"] = {"before": 14, "after": 1, "ordinary_income_or_expense": false}
	screen.route_ui.show_route(screen.run_state)
	await suite.capture("13a-food-hud")
	var before: Dictionary = screen.run_state.export_data()
	suite.check(screen.select_route_node("L1_N1") and screen.ration_model.pending() and screen.run_state.export_data() == before, "Shortage opens actual ration UI before entering a room")
	await suite.capture("13a-ration-empty-selection")
	await click(screen.ration_ui.member_buttons["RUN_DOG_1"])
	await suite.capture("13a-ration-selected-member")
	await click(screen.ration_ui.cancel_button)
	suite.check(screen.run_state.export_data() == before and not screen.ration_model.pending(), "Real ration cancel keeps the map and resources unchanged")
	screen.select_route_node("L1_N1")
	await click(screen.ration_ui.member_buttons["RUN_DOG_2"])
	await click(screen.ration_ui.confirm_button)
	suite.check(screen.run_state.current_node_id == "L1_N1" and screen.run_state.supply.food == 0 and screen.run_state.party_members[0].hunger == 1 and screen.run_state.party_members[0].current_stress == 2 and screen.run_state.party_members[1].hunger == 0 and screen.run_state.supply.shortage_count == 1, "Real ration confirmation feeds only the chosen member and applies hunger once")
	screen.skip_recruitment()
	screen.finish_utility_node()
	suite.check(screen.show_squad_overview(), "Actual Hunger state is visible in the squad overview after ration confirmation")
	await suite.capture("13a-hunger-squad")
	screen.squad_overview.hide()
	screen.select_route_node("L2_N1")
	suite.check(screen.ration_model.pending() and screen.ration_model.can_confirm(), "Zero food still requires explicit empty allocation confirmation")
	await suite.capture("13a-ration-zero-food")
	await click(screen.ration_ui.confirm_button)
	suite.check(screen.battle != null and screen.battle.player_units[0].stress == 4 and screen.battle.player_units[1].stress == 2 and screen.run_state.party_members[0].hunger == 2, "Hunger stress reaches the next actual Battle without extra HP or AP penalties")
	await suite.capture("13a-hunger-next-battle")
	screen.battle.enemy_turn_delay = 60.0
	await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Run D second Battle initial presentation drains")
	suite.check(screen.battle.debug_clear_battle(), "Run D completes its shortage Battle with honest DebugClear")
	await wait_until(func() -> bool: return screen.battle == null, "Run D second Battle releases")
	screen.skip_reward()
	screen.begin_route_selection()
	suite.check(screen.request_retreat() and screen.confirm_retreat(), "Controlled shortage Run D ends with a terminal summary")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	suite.write_json_11bc("controlled-run-d-" + mode + ".json", screen.summary_data())
	await suite.capture("13a-shortage-summary")


func click(button: Button) -> void:
	await suite.process_frame
	await suite.process_frame
	suite.check(button.is_visible_in_tree() and not button.disabled, "Real ration input targets an enabled visible button")
	await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

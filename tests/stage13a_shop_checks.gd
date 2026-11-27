extends Resource

const SupplyChecks = preload("res://tests/stage13a_supply_checks.gd")
const State = preload("res://run/run_state.gd")
const Rest = preload("res://run/run_rest_model.gd")
const Model = preload("res://run/run_shop_model.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Plain = preload("res://run/battle_result_data.gd")
var suite: Variant


func fixture(seed_value: int) -> State:
	var helper := SupplyChecks.new()
	var state: State = helper.after_first(seed_value, 2, 0)
	state.select_route_node("L1_N0")
	var rest := Rest.new(state)
	rest.begin_node()
	rest.skip()
	state.complete_route_node(rest.last_change)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	state.select_route_node("L2_N0")
	helper.finish_battle(state)
	state.select_route_node("L3_N0")
	state.supply.currency = 12
	state.party_members[0].current_hp = 1
	state.party_members[0].current_stress = 5
	return state


func run(test_suite: Variant) -> void:
	suite = test_suite
	for seed_value: int in 100:
		var state := fixture(seed_value)
		var model := Model.new(state)
		suite.check(model.begin_node() and model.get_products().size() == 3, "Shop opens a finite cached three-service inventory: " + str(seed_value))
		var before := state.export_data()
		var detached := model.get_products()
		detached[0].stock = 999
		suite.check(model.begin_node() and model.get_products()[0].stock == 2 and state.export_data() == before and not model.choose_product("UNKNOWN") and not model.select_member("UNKNOWN"), "Reopen and detached product data cannot reset stock or consume currency: " + str(seed_value))
		var product: String = ["FOOD_PACK", "MEDICAL", "CALM"][seed_value % 3]
		model.select_member("RUN_DOG_1")
		suite.check(model.choose_product(product) and not model.close() and model.cancel() and state.export_data() == before, "Pending purchase and cancel leave resources, members and inventory unchanged: " + str(seed_value))
		model.choose_product(product)
		var transaction := model.pending.duplicate(true)
		var stale := Model.new(state)
		stale.begin_node()
		stale.select_member("RUN_DOG_1")
		stale.choose_product(product)
		suite.check(model.confirm() and state.supply.currency == int(before.supply_state.currency) - int(transaction.price) and state.supply.food == transaction.food_after and state.party_members[0].current_hp == (transaction.hp_after if product == "MEDICAL" else 1) and state.party_members[0].current_stress == (transaction.stress_after if product == "CALM" else 5), "Shop atomically spends exactly the quote and grants the chosen service: " + str(seed_value))
		var after := state.export_data()
		suite.check(not model.confirm() and not stale.confirm() and model.begin_node() and state.export_data() == after and state.shop_purchase_history.size() == 1 and state.supply.currency_expenses.size() == 1 and Plain.is_plain(after), "Duplicate and stale confirmations cannot grant another service: " + str(seed_value))
		suite.check(model.close() and not stale.close() and state.shop_visit_history.size() == 1 and state.complete_route_node(model.last_change) and state.transition_to(State.RunPhase.ROUTE_SELECTION) and state.select_route_node("L4_N0"), "Shop closes once and advances to its connected next Battle: " + str(seed_value))
		if seed_value % 10 == 0: await suite.process_frame
	var limited := fixture(155)
	var model := Model.new(limited)
	model.begin_node()
	for index: int in 2:
		suite.check(model.choose_product("FOOD_PACK") and model.confirm(), "Each finite food pack requires a separate explicit purchase intent")
	var limited_before := limited.export_data()
	suite.check(not model.choose_product("FOOD_PACK") and limited.export_data() == limited_before and model.get_products()[0].stock == 0 and limited.shop_purchase_history.size() == 2, "Depleted food stock cannot be bought or reset by reopening")
	limited.supply.currency = 0
	model.select_member("RUN_DOG_1")
	var poor_before := limited.export_data()
	suite.check(not model.choose_product("MEDICAL") and not model.confirm() and limited.export_data() == poor_before, "Insufficient funds cannot spend or grant a service")
	var changed := fixture(156)
	var pending := Model.new(changed)
	pending.begin_node()
	pending.select_member("RUN_DOG_1")
	pending.choose_product("MEDICAL")
	changed.party_members[0].is_active = false
	changed.party_members[0].departure_reason = "DISMISSED"
	var changed_before := changed.export_data()
	suite.check(not pending.confirm() and not pending.select_member("RUN_DOG_1") and changed.export_data() == changed_before, "A dismissed recipient invalidates the entire pending transaction")
	var full := fixture(157)
	full.party_members[0].current_hp = full.party_members[0].stats_snapshot.max_hp
	full.party_members[0].current_stress = 0
	var no_effect := Model.new(full)
	no_effect.begin_node()
	no_effect.select_member("RUN_DOG_1")
	suite.check(not no_effect.choose_product("MEDICAL") and not no_effect.choose_product("CALM"), "Full HP and zero stress services cannot charge for no effect")
	await actual_shop()
	suite.ecosystem_observations["shop"] = {"controlled_entries_exits": 100, "services": ["FOOD_PACK", "MEDICAL", "CALM"], "finite_stock": [2, 1, 1], "debug_assisted": true}


func actual_shop() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	var screen: Variant = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	await frames()
	suite.check(screen.start_run(42, Helpers.new().members()), "Actual Shop fixture starts a two-member V3 Run")
	for floor_index: int in range(4):
		if floor_index in [0, 2]:
			suite.check(screen.select_route_node("L%d_N0" % floor_index), "Shop fixture legal Battle opens")
			screen.battle.enemy_turn_delay = 60.0
			await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Shop fixture Battle presentation drains")
			screen.battle.debug_clear_battle()
			await wait_until(func() -> bool: return screen.battle == null, "Shop fixture Battle releases")
			screen.skip_reward()
			screen.begin_route_selection()
		elif floor_index == 1:
			suite.check(screen.select_route_node("L1_N0") and screen.skip_rest_node() and screen.finish_utility_node(), "Shop fixture passes the real Camp without an extra reward")
		else:
			screen.run_state.supply.currency = 12
			screen.run_state.party_members[0].current_hp = 1
			screen.run_state.party_members[0].current_stress = 5
			screen.run_state.node_history.back().details["controlled_shop_fixture"] = "12_CURRENCY_INJURED_STRESSED_TARGET"
			screen.route_ui.route_scroll.ensure_control_visible(screen.route_ui.node_buttons["L3_N0"])
			await click(screen.route_ui.node_buttons["L3_N0"])
	await wait_until(func() -> bool: return screen.route_ui.active_proxy_count() == 0, "Shop route transition settles")
	await suite.capture("13a-shop-inventory")
	await click(screen.shop_ui.member_buttons["RUN_DOG_1"])
	var before: Dictionary = screen.run_state.export_data()
	await click(screen.shop_ui.choice_buttons[0])
	await wait_until(func() -> bool: return not screen.shop_ui.presentation_busy(), "Shop confirmation presentation drains")
	await suite.capture("13a-shop-purchase-confirmation")
	await click(screen.shop_ui.cancel_button)
	suite.check(screen.run_state.export_data() == before, "Actual shop cancellation preserves exact business state")
	for product: String in ["FOOD_PACK", "MEDICAL", "CALM", "FOOD_PACK"]:
		for button: Button in screen.shop_ui.choice_buttons:
			if button.get_meta("choice_id") == product:
				await click(button)
				break
		await wait_until(func() -> bool: return not screen.shop_ui.presentation_busy(), "Purchase confirmation becomes ready")
		await click(screen.shop_ui.confirm_button)
		await suite.capture("13a-shop-" + product.to_lower() + "-result")
		await click(screen.shop_ui.next_button)
	suite.check(screen.run_state.shop_purchase_history.size() == 4 and screen.run_state.shop_inventories.L3_N0.FOOD_PACK == 0 and screen.run_state.shop_inventories.L3_N0.MEDICAL == 0 and screen.run_state.shop_inventories.L3_N0.CALM == 0 and screen.run_state.supply.currency == 3, "Real Shop sells each finite service with exact currency totals")
	await suite.capture("13a-shop-stock-depleted")
	var inventory: Dictionary = screen.run_state.shop_inventories.duplicate(true)
	screen.shop_ui.hide()
	screen._show_shop()
	suite.check(screen.run_state.shop_inventories == inventory, "Real shop reopen preserves depleted inventory")
	await click(screen.shop_ui.skip_button)
	suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.completed_node_ids.size() == 4 and screen.run_state.shop_visit_history.size() == 1, "Real Shop returns to persistent map with one closed visit")
	await suite.capture("13a-map-after-shop")


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func click(button: Button) -> void:
	await frames()
	suite.check(button.is_visible_in_tree() and not button.disabled, "Real shop input targets a visible enabled button")
	await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

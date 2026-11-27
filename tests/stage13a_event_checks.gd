extends Resource

const SupplyChecks = preload("res://tests/stage13a_supply_checks.gd")
const State = preload("res://run/run_state.gd")
const Model = preload("res://run/run_event_model.gd")
const Catalog = preload("res://run/run_event_catalog.gd")
const Seeds = preload("res://run/run_seed.gd")
const Builds = preload("res://run/recruit_build_generator.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Plain = preload("res://run/battle_result_data.gd")
var suite: Variant
var seen: Dictionary = {}


func fixture(seed_value: int) -> State:
	var state: State = SupplyChecks.new().after_first(seed_value, 2, 2)
	state.select_route_node("L1_N2")
	state.party_members[0].current_hp = 1
	state.party_members[0].current_stress = 5
	return state


func run(test_suite: Variant) -> void:
	suite = test_suite
	var generator := Builds.new()
	for seed_value: int in 1000:
		var state := fixture(seed_value)
		var route := state.route_graph.export_data()
		var recruit_plan: Dictionary = generator.generate(state, Seeds.recruit_offer_seed(seed_value, "FUTURE", 0), "FUTURE", 0) if seed_value < 20 else {}
		var model := Model.new(state)
		suite.check(model.begin_node() and model.get_offer().choices.size() == 2 and model.generation_count == 1, "Event room caches one of five two-choice plans: " + str(seed_value))
		var plan := model.get_offer()
		if not seen.has(plan.id): seen[plan.id] = seed_value
		var before := state.export_data()
		var detached := model.get_offer()
		detached.choices.clear()
		suite.check(model.begin_node() and model.get_offer() == plan and model.generation_count == 1 and state.export_data() == before and state.route_graph.export_data() == route, "Reopening and detached event previews never reroll or advance: " + str(seed_value))
		if seed_value < 20:
			suite.check(generator.generate(state, Seeds.recruit_offer_seed(seed_value, "FUTURE", 0), "FUTURE", 0) == recruit_plan, "Actual Recruit generator is independent from event generation: " + str(seed_value))
		var recreated := Model.new(state)
		suite.check(recreated.begin_node() and recreated.get_offer() == plan and recreated.generation_count == 1 and not model.select_member("UNKNOWN") and not model.choose("UNKNOWN") and state.export_data() == before, "Recreated event restores its cache and invalid actions have no effect: " + str(seed_value))
		var choice: Dictionary = plan.choices[seed_value % 2]
		model.select_member("RUN_DOG_1")
		suite.check(model.choose(choice.id) and state.event_history.size() == 1 and state.recruitment_history.is_empty() and state.party_members.size() == 2 and Plain.is_plain(state.export_data()), "Event commits exactly one implemented resource/member effect without recruitment: " + str(seed_value))
		var after := state.export_data()
		suite.check(not model.choose(choice.id) and not model.skip() and not recreated.choose(choice.id) and state.export_data() == after, "Resolved and stale event models cannot pay twice: " + str(seed_value))
		var replay := fixture(seed_value)
		var replay_model := Model.new(replay)
		replay_model.begin_node()
		replay_model.select_member("RUN_DOG_1")
		suite.check(replay_model.choose(choice.id) and replay.export_data() == after, "Same seed and choices replay the entire event outcome: " + str(seed_value))
		suite.check(state.complete_route_node(model.last_change) and state.transition_to(State.RunPhase.ROUTE_SELECTION) and state.select_route_node("L2_N2"), "Event returns to a connected next Battle: " + str(seed_value))
		if seed_value % 25 == 0: await suite.process_frame
	suite.check(seen.size() == Catalog.EVENTS.size(), "One thousand seeds reach every declared event")
	for event_id: String in seen:
		var state := fixture(seen[event_id])
		var model := Model.new(state)
		model.begin_node()
		var before := state.export_data()
		suite.check(model.skip() and state.supply.export_data().food == before.supply_state.food and state.supply.currency == before.supply_state.currency and state.party_member_history == before.party_members, "Safe event leave applies no extra resource or member change: " + event_id)
	await actual_events()
	suite.ecosystem_observations["events"] = {"event_seeds": 1000, "event_examples": seen, "replay": true, "independent_actual_recruit_samples": 20, "debug_assisted": true}


func actual_events() -> void:
	for event_id: String in seen:
		if is_instance_valid(suite.run_screen):
			suite.run_screen.shutdown()
			suite.run_screen.free()
		var screen: Variant = RunScene.instantiate()
		suite.run_screen = screen
		suite.root.add_child(screen)
		suite.current_scene = screen
		await suite.process_frame
		suite.check(screen.start_run(seen[event_id], Helpers.new().members()) and screen.select_route_node("L0_N2"), "Real event fixture opens a normal first Battle")
		screen.battle.enemy_turn_delay = 60.0
		await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Event fixture initial presentation drains")
		screen.battle.debug_clear_battle()
		await wait_until(func() -> bool: return screen.battle == null, "Event fixture Battle releases")
		screen.skip_reward()
		screen.begin_route_selection()
		screen.run_state.party_members[0].current_hp = 1
		screen.run_state.node_history.back().details["controlled_event_fixture"] = "INJURED_TARGET_FOR_EVENT_OPTIONS"
		await click(screen.route_ui.node_buttons["L1_N2"])
		await wait_until(func() -> bool: return screen.route_ui.active_proxy_count() == 0, "Event map transition settles")
		suite.check(screen.event_model.get_offer().id == event_id and screen.event_ui.visible, "Real event room uses the cached independent seed")
		await suite.capture("13a-event-" + event_id.to_lower() + "-choices")
		var before: Dictionary = screen.run_state.export_data()
		screen.event_ui.hide()
		screen._show_event()
		suite.check(screen.run_state.export_data() == before, "Actual event UI reopens the same cached plan")
		await click(screen.event_ui.member_buttons["RUN_DOG_1"])
		await click(screen.event_ui.choice_buttons[0])
		suite.check(screen.event_model.resolved and screen.run_state.event_history.size() == 1, "Real event choice commits exactly once")
		await suite.capture("13a-event-" + event_id.to_lower() + "-result")
		await click(screen.event_ui.next_button)
		suite.check(screen.run_state.run_phase == State.RunPhase.ROUTE_SELECTION and screen.run_state.completed_node_ids == ["L0_N2", "L1_N2"], "Real event returns to the persistent map")
		await suite.capture("13a-map-after-event-" + event_id.to_lower())


func click(button: Button) -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame
	suite.check(button.is_visible_in_tree() and not button.disabled, "Real event input uses a visible enabled button")
	await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

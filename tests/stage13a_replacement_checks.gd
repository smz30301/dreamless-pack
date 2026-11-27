extends Resource

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Model = preload("res://run/run_recruitment_model.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RunScene = preload("res://scenes/run_test.tscn")
const Reward = preload("res://run/run_reward_model.gd")

var suite: Variant
var screen: Variant


func fixture(seed_value: int) -> State:
	var state := State.new(seed_value)
	state.party_members = Helpers.new().members()
	state.initialize_route_graph()
	state.transition_to(State.RunPhase.READY)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	state.select_route_node("L0_N1")
	state.transition_to(State.RunPhase.IN_BATTLE)
	state.transition_to(State.RunPhase.BATTLE_RESULT)
	preload("res://tests/stage13a_supply_checks.gd").new().apply_victory(state)
	state.complete_route_node({"fixture": "CONTROLLED_MODEL_PROGRESSION"})
	state.transition_to(State.RunPhase.SKILL_REWARD)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	state.select_route_node("L1_N1")
	for number: int in range(3, 5): state.party_members.append(Member.create_for_setup("RUN_DOG_%d" % number, "DOG_A", ["mark_prey", "backstab"]))
	return state


func run(test_suite: Variant) -> void:
	suite = test_suite
	for seed_value: int in 100:
		var state := fixture(seed_value)
		var model := Model.new(state)
		suite.check(model.begin_node() and model.get_offer().candidates.size() == 3, "V3 full squad still has three cached formal candidates: " + str(seed_value))
		var offer := model.get_offer()
		var before := state.export_data()
		var candidate_id: String = offer.candidates[0].candidate_id
		suite.check(model.choose_candidate(candidate_id) and not model.confirm() and not model.choose_dismissed_member("UNKNOWN") and model.choose_dismissed_member("RUN_DOG_1") and model.reselect_dismissed_member() and model.choose_dismissed_member("RUN_DOG_2") and model.cancel(), "Replacement supports pending, old-member reselection and cancel: " + str(seed_value))
		suite.check(state.export_data() == before and model.get_offer() == offer and model.generation_count == 1, "Cancel preserves all business data, cache, generation and deck: " + str(seed_value))
		var old: Member = state.party_members[0]
		old.current_hp -= 1
		old.current_stress = 2
		old.hunger = 3
		var old_build := old.active_skill_ids.duplicate()
		var deck := state.run_deck_state.export_data()
		var stale := Model.new(state)
		stale.begin_node()
		suite.check(model.choose_candidate(candidate_id) and model.choose_dismissed_member(old.run_member_id) and model.confirm(), "Atomic full replacement commits: " + str(seed_value))
		var recruited: Member = state.party_members.back()
		suite.check(state.living_members().size() == 4 and state.party_members.size() == 5 and not old.is_active and old.is_alive and old.departure_reason == "DISMISSED" and old.dismissed_floor == 1 and old.current_stress == 2 and old.hunger == 3 and old.active_skill_ids == old_build and state.death_history.is_empty(), "Dismissal preserves history and build without causing death: " + str(seed_value))
		suite.check(recruited.run_member_id == "RUN_DOG_5" and recruited.current_hp == recruited.stats_snapshot.max_hp and recruited.current_stress == 0 and recruited.hunger == 0 and recruited.battles_participated == 0 and recruited.active_skill_ids[2].is_empty() and state.run_deck_state.export_data() == deck, "Fresh recruit inherits no old runtime, hunger or metrics; deck preserved: " + str(seed_value))
		suite.check(not model.confirm() and not stale.choose_candidate(candidate_id) and not stale.skip() and state.recruitment_history.size() == 1 and model.last_change.dismissed_member_id == old.run_member_id, "Repeated and stale commits are rejected: " + str(seed_value))
		state.run_phase = State.RunPhase.SKILL_REWARD
		var reward := Reward.new(state, [])
		reward.begin_reward()
		suite.check(not reward.select_member(old.run_member_id), "Dismissed members cannot receive skill rewards: " + str(seed_value))
		if seed_value % 10 == 0: await suite.process_frame
	var invalid := fixture(222)
	var model := Model.new(invalid)
	model.begin_node()
	model.choose_candidate(model.get_offer().candidates[0].candidate_id)
	model.choose_dismissed_member("RUN_DOG_1")
	invalid.party_members[0].is_alive = false
	invalid.party_members[0].current_hp = 0
	var invalid_before := invalid.export_data()
	suite.check(not model.confirm() and invalid.export_data() == invalid_before, "A target that died before commit rejects the entire transaction")
	var malformed := fixture(223)
	var bad := Model.new(malformed)
	bad.begin_node()
	bad.choose_candidate(bad.get_offer().candidates[0].candidate_id)
	bad.choose_dismissed_member("RUN_DOG_1")
	bad.offers_cache[bad.node_id].candidates[0].template_id = "UNKNOWN"
	var bad_before := malformed.export_data()
	suite.check(not bad.confirm() and malformed.export_data() == bad_before, "Malformed new member fails before identity allocation or dismissal")
	await actual_three_recruits()
	suite.ecosystem_observations["replacement"] = {"controlled_replacements": 100, "real_route": "three Recruit rooms followed by fourth Battle", "debug_assisted": true}


func actual_three_recruits() -> void:
	if is_instance_valid(suite.run_screen):
		suite.run_screen.shutdown()
		suite.run_screen.free()
	var helpers := Helpers.new()
	helpers.suite = suite
	screen = RunScene.instantiate()
	suite.run_screen = screen
	suite.root.add_child(screen)
	suite.current_scene = screen
	await frames()
	suite.check(screen.start_run(42, helpers.members()), "Controlled Run C starts with two actual members")
	for floor_index: int in 8:
		await frames()
		var id := "L%d_N%d" % [floor_index, 2 if floor_index == 6 else 1]
		var button: Button = screen.route_ui.node_buttons[id]
		screen.route_ui.route_scroll.ensure_control_visible(button)
		await click(button)
		if screen.ration_model.pending():
			var recipients: Array[String] = screen.run_state.active_party_member_ids.slice(0, screen.run_state.supply.food)
			for member_id: String in recipients: await click(screen.ration_ui.member_buttons[member_id])
			await click(screen.ration_ui.confirm_button)
		if floor_index in [0, 2, 4, 7]:
			if not is_instance_valid(screen.battle):
				suite.check(false, "Run C Battle opens: " + id)
				return
			screen.battle.enemy_turn_delay = 60.0
			await wait_until(func() -> bool: return not screen.battle.presentation_busy(), "Run C Battle initial presentation drains")
			if floor_index == 7:
				var actual: Array[String] = []
				for actor: Node2D in screen.battle.player_units: actual.append(String(actor.name))
				suite.check(actual.size() == 4 and actual == screen.run_state.active_party_member_ids and not actual.has("RUN_DOG_1") and actual.has("RUN_DOG_5"), "Fourth actual Battle contains only the four current members after replacement")
				await suite.capture("13a-replacement-next-battle")
			await click(screen.debug_clear_button)
			await wait_until(func() -> bool: return screen.battle == null, "Run C Battle releases")
			if floor_index < 7:
				await click(screen.reward_ui.skip_button)
				await wait_until(func() -> bool: return not screen.reward_ui.next_button.disabled, "Run C skill reward resolves")
				await click(screen.reward_ui.next_button)
		elif floor_index == 6:
			await click(screen.node_ui.skip_button)
			await click(screen.node_ui.next_button)
		else:
			await suite.capture("13a-recruit-%d-candidates" % floor_index)
			var before: Dictionary = screen.run_state.export_data()
			await click(screen.recruitment_ui.choice_buttons[0])
			if floor_index == 5:
				suite.check(screen.recruitment_ui.member_buttons.size() == 4, "Full Recruit shows the four current members for dismissal")
				await suite.capture("13a-recruit-dismissal-selection")
				await click(screen.recruitment_ui.member_buttons["RUN_DOG_1"])
				suite.check(screen.run_state.export_data() == before, "Clicking an old member only opens comparison")
				await suite.capture("13a-recruit-comparison")
				suite.root.size = Vector2i(1152, 648)
				await frames()
				suite.check(suite.root.get_visible_rect().encloses(screen.recruitment_ui.confirm_button.get_global_rect()) and suite.root.get_visible_rect().encloses(screen.recruitment_ui.reselect_button.get_global_rect()), "Replacement actions fit the minimum supported viewport")
				await suite.capture("13a-recruit-comparison-1152")
				suite.root.size = Vector2i(1280, 800)
				await frames()
				await click(screen.recruitment_ui.reselect_button)
				await click(screen.recruitment_ui.cancel_button)
				suite.check(screen.run_state.export_data() == before, "Real UI cancel preserves all members and cached candidates")
				await suite.capture("13a-recruit-cancelled")
				await click(screen.recruitment_ui.choice_buttons[1])
				await click(screen.recruitment_ui.member_buttons["RUN_DOG_1"])
			await wait_until(func() -> bool: return screen.recruitment_ui.confirm_button.visible and not screen.recruitment_ui.confirm_button.disabled, "Run C recruit final confirmation is ready")
			await click(screen.recruitment_ui.confirm_button)
			await wait_until(func() -> bool: return screen.recruitment_model.resolved and not screen.recruitment_ui.next_button.disabled, "Run C recruitment resolves")
			await suite.capture("13a-recruit-%d-complete" % floor_index)
			await click(screen.recruitment_ui.next_button)
			suite.check(screen.run_state.living_members().size() == (3 if floor_index == 1 else 4), "Run C active squad grows from two to three to four and stays four")
			if floor_index == 5:
				suite.check(screen.show_squad_overview(), "Replacement opens the real four-member squad history")
				await suite.capture("13a-replacement-four-squad")
				screen.squad_overview.hide()
	suite.check(screen.run_state.recruitment_history.size() == 3 and screen.run_state.recruitment_history[2].type == "REPLACE" and screen.run_state.party_members.size() == 5 and screen.run_state.death_history.is_empty(), "Run C retains three Recruit records, dismissed history and no false deaths")
	await suite.capture("13a-replacement-summary")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	suite.write_json_11bc("controlled-run-c-" + mode + ".json", screen.summary_data())


func frames() -> void:
	await suite.process_frame
	await suite.process_frame
	await suite.process_frame


func click(button: Button) -> void:
	await frames()
	var valid: bool = is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled and suite.root.get_visible_rect().encloses(button.get_global_rect())
	suite.check(valid, "Real Godot input targets a visible enabled replacement/route button")
	if valid: await suite.click_at(button.get_global_rect().get_center())


func wait_until(predicate: Callable, description: String) -> void:
	var started := Time.get_ticks_msec()
	while not predicate.call() and Time.get_ticks_msec() - started < 10000: await suite.process_frame
	suite.check(predicate.call(), description)

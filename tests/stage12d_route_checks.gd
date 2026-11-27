extends Resource

const State = preload("res://run/run_state.gd")
const Profile = preload("res://run/run_route_profile.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Generator = preload("res://run/run_route_graph_generator.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const Seeds = preload("res://run/run_seed.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")


func run(suite: Variant) -> void:
	suite.check(RouteNode.NodeType.BATTLE == 0 and RouteNode.NodeType.REST == 1 and RouteNode.NodeType.CARD_REWARD == 2 and RouteNode.NodeType.TRAIT_REWARD == 3 and RouteNode.NodeType.RECRUIT == 4, "Recruit NodeType appends without changing any old ordinal")
	suite.check(State.RunPhase.size() == 15 and State.RunPhase.TRAIT_REWARD == 13 and State.RunPhase.RECRUITMENT == 14, "Recruitment appends phase 14 and all old ordinals stay stable")
	var recruitment_nodes: int = 0
	for value: int in 100:
		var v1 := Generator.generate(value, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_V1)
		var v2 := Generator.generate(value, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_RECRUITMENT_V2)
		suite.check(v1.validate().is_empty() and v2.validate().is_empty() and v2.layers.size() == 7 and v2.nodes.size() == 14, "Both route profiles validate seed " + str(value))
		suite.check(v1.diagnostics == v2.diagnostics, "Recruitment utility allocation preserves original Battle assignments and difficulty seed " + str(value))
		for layer: int in [1, 3, 5]:
			var actual: Array[int] = []
			for id: String in v2.layers[layer]:
				var node := v2.get_node(id)
				actual.append(node.node_type)
				if node.node_type == RouteNode.NodeType.RECRUIT:
					recruitment_nodes += 1
					suite.check(node.display_name == "招募新成员" and not node.preview_data.has("candidates"), "Route exposes recruitment without uncached candidate content " + id)
			actual.sort()
			var expected: Array = Profile.utility_pairs(Profile.ROUTE_PROFILE_RECRUITMENT_V2)[layer >> 1]
			expected.sort()
			suite.check(actual == expected, "V2 correct resource tradeoff layer " + str(layer))
		var replay := Generator.generate(value, Encounters.ENCOUNTERS, Profile.ROUTE_PROFILE_RECRUITMENT_V2)
		suite.check(replay.export_data() == v2.export_data(), "V2 deterministic complete graph replay " + str(value))
		var recruit_seed := Seeds.recruit_offer_seed(value, "L1_N0", 0)
		suite.check(recruit_seed != Seeds.recruit_offer_seed(value, "L3_N0", 0) and recruit_seed != Seeds.recruit_offer_seed(value, "L1_N0", 1) and recruit_seed not in [Seeds.route_graph_seed(value), Seeds.battle_seed(value, 0), Seeds.reward_seed(value, 0, "RUN_DOG_1", 0), Seeds.card_reward_seed(value, "L1_N0", 0), Seeds.trait_reward_seed(value, "L1_N0", "RUN_DOG_1", 0)], "Recruit domain is independently framed by node and generation seed " + str(value))
	var state := State.new(42)
	state.route_profile = preload("res://run/run_route_profile.gd").ROUTE_PROFILE_RECRUITMENT_V2
	state.party_members = Helpers.new().members()
	suite.check(state.route_profile == Profile.ROUTE_PROFILE_RECRUITMENT_V2 and state.initialize_route_graph().is_empty(), "Explicit legacy V2 Run retains its profile and graph")
	suite.check(state.transition_to(State.RunPhase.READY) and state.transition_to(State.RunPhase.ROUTE_SELECTION), "V2 starts with explicit Route Selection")
	var first: String = state.route_graph.get_available_node_ids()[0]
	suite.check(state.select_route_node(first) and state.transition_to(State.RunPhase.IN_BATTLE) and state.transition_to(State.RunPhase.BATTLE_RESULT) and state.complete_route_node() and state.transition_to(State.RunPhase.SKILL_REWARD) and state.transition_to(State.RunPhase.ROUTE_SELECTION), "V2 keeps Battle and Skill Reward phase progression")
	var id := ""
	for available: String in state.route_graph.get_available_node_ids():
		if state.route_graph.get_node(available).node_type == RouteNode.NodeType.RECRUIT: id = available
	suite.check(state.select_route_node(id) and state.run_phase == State.RunPhase.RECRUITMENT and not state.select_route_node(id) and state.current_encounter_id().is_empty(), "Recruit entry locks the route and cannot create a Battle or reenter")
	suite.check(state.complete_route_node({"type": "SKIP"}) and state.transition_to(State.RunPhase.ROUTE_SELECTION) and not state.select_route_node(id), "Recruit completion advances once and cannot return to the old node")
	var helpers := Helpers.new()
	helpers.suite = suite
	var screen: Variant = await helpers.fresh()
	suite.check(screen.set_route_profile(Profile.ROUTE_PROFILE_RECRUITMENT_V2) and screen.start_run(42, helpers.members()), "Actual controller starts an explicit V2 fixture")
	suite.check(screen.route_ui.preview_node(id) and screen.route_ui.preview_label.text.contains("当前队伍人数：2 / 4") and not screen.set_route_profile(Profile.ROUTE_PROFILE_V1), "Recruit preview shows three choices and living capacity while active Run profile is locked")
	await suite.capture("12d-04-v2-route")
	await suite.capture("12d-06-recruit-preview")
	suite.ecosystem_observations["route_v2"] = {"actual_seed_count": 100, "actual_recruit_nodes": recruitment_nodes, "battle_assignments_identical_to_v1": true}

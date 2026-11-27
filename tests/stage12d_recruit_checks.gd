extends Resource

const State = preload("res://run/run_state.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Model = preload("res://run/run_recruitment_model.gd")
const Generator = preload("res://run/recruit_build_generator.gd")
const Helpers = preload("res://tests/stage12a_result_checks.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")


func state_at_recruit(seed_value: int = 42, layer: int = 1) -> State:
	var state := State.new(seed_value)
	state.route_profile = preload("res://run/run_route_profile.gd").ROUTE_PROFILE_RECRUITMENT_V2
	state.party_members = Helpers.new().members()
	state.initialize_route_graph()
	state.transition_to(State.RunPhase.READY)
	state.transition_to(State.RunPhase.ROUTE_SELECTION)
	advance_to_recruit(state, layer)
	return state


func advance_to_recruit(state: State, target_layer: int) -> bool:
	for step: int in 7:
		var available := state.route_graph.get_available_node_ids()
		if available.is_empty(): return false
		var layer: int = state.route_graph.get_node(available[0]).layer_index
		var chosen: String = available[0]
		if layer == target_layer:
			for id: String in available:
				if state.route_graph.get_node(id).node_type == RouteNode.NodeType.RECRUIT: chosen = id
		if not state.select_route_node(chosen): return false
		if layer == target_layer: return state.run_phase == State.RunPhase.RECRUITMENT
		if layer % 2 == 0:
			state.transition_to(State.RunPhase.IN_BATTLE)
			state.transition_to(State.RunPhase.BATTLE_RESULT)
			state.complete_route_node({"fixture": "CONTROLLED_MODEL_PROGRESSION"})
			state.transition_to(State.RunPhase.SKILL_REWARD)
		else: state.complete_route_node({"type": "SKIP", "fixture": "CONTROLLED_MODEL_PROGRESSION"})
		state.transition_to(State.RunPhase.ROUTE_SELECTION)
	return false


func run(suite: Variant) -> void:
	var state := state_at_recruit()
	var model := Model.new(state)
	var initial := state.party_member_history
	suite.check(model.begin_node() and model.get_offer().candidates.size() == 3 and state.recruit_offer_history.size() == 1, "Recruit entry generates exactly one cached three-candidate offer")
	var plan := model.get_offer()
	var id: String = plan.candidates[0].candidate_id
	suite.check(not model.confirm() and not model.choose_candidate("UNKNOWN") and model.choose_candidate(id) and state.party_member_history == initial, "Choosing only enters pending confirmation and never writes a member")
	suite.check(model.cancel() and model.begin_node() and model.get_offer() == plan and model.generation_count == 1 and state.recruit_offer_history.size() == 1, "Cancel and repeated entry preserve the exact cached candidates and generation count")
	var detached := model.get_offer()
	detached.candidates[0].active_skill_ids.clear()
	suite.check(model.get_offer() == plan, "Returned offer data cannot mutate the owned candidate cache")
	var reconstructed := Model.new(state)
	suite.check(reconstructed.begin_node() and reconstructed.get_offer() == plan and reconstructed.generation_count == 1, "Recreated model restores the existing offer without consuming RNG")
	suite.check(model.choose_candidate(id) and model.confirm() and state.living_members().size() == 3 and state.recruitment_history.size() == 1 and not reconstructed.choose_candidate(id) and not reconstructed.skip(), "One confirm adds a third member; stale model cannot duplicate the award or skip it again")
	var recruited: Member = state.party_members.back()
	suite.check(recruited.run_member_id == "RUN_DOG_3" and recruited.source == "RECRUIT" and recruited.source_node_id == state.current_node_id and recruited.joined_after_battle == 1 and recruited.battles_participated == 0 and recruited.damage_taken_total == 0, "Recruit receives fresh identity, source, timing and zero prior combat metrics")
	suite.check(recruited.active_skill_ids.slice(0, 2) == plan.candidates[0].active_skill_ids and recruited.active_skill_ids[2].is_empty() and recruited.trait_id == plan.candidates[0].trait_id and recruited.current_hp == recruited.stats_snapshot.max_hp and recruited.current_stress == 0, "Confirmed recruit copies formal build with full HP and no stress or combat runtime")
	suite.check(state.complete_route_node(model.last_change) and state.transition_to(State.RunPhase.ROUTE_SELECTION) and advance_to_recruit(state, 3), "Third member advances through normal route phases to second Recruit node")
	suite.check(model.begin_node() and model.generation_count == 2 and model.choose_candidate(model.get_offer().candidates[1].candidate_id) and model.confirm() and state.living_members().size() == 4, "Second cached Recruit node adds the fourth member and uses its own generation")
	var full := state_at_recruit(8)
	for number: int in range(3, 5): full.party_members.append(Member.create_for_setup("RUN_DOG_%d" % number, "DOG_A", ["mark_prey", "backstab"]))
	var full_model := Model.new(full)
	var full_before := full.party_member_history
	suite.check(full_model.begin_node() and full_model.get_offer().full_party and not full_model.choose_candidate(id) and not full_model.confirm() and full_model.skip() and full.party_member_history == full_before, "Four living members receive a full-party view and can only skip without compensation")
	var replacement := state_at_recruit(8)
	for number: int in range(3, 5): replacement.party_members.append(Member.create_for_setup("RUN_DOG_%d" % number, "DOG_A", ["mark_prey", "backstab"]))
	replacement.party_members[1].current_hp = 0
	replacement.party_members[1].is_alive = false
	var replacement_model := Model.new(replacement)
	suite.check(replacement_model.begin_node() and replacement_model.choose_candidate(replacement_model.get_offer().candidates[0].candidate_id) and replacement_model.confirm() and replacement.living_members().size() == 4 and replacement.party_members.size() == 5 and replacement.party_members.back().run_member_id == "RUN_DOG_5", "A dead historical slot permits one uniquely identified replacement and never removes the death")
	for phase: int in State.RunPhase.values():
		if phase == State.RunPhase.RECRUITMENT: continue
		var invalid := state_at_recruit()
		invalid.run_phase = phase as State.RunPhase
		var inactive := Model.new(invalid)
		var before := invalid.export_data()
		suite.check(not inactive.begin_node() and not inactive.choose_candidate(id) and not inactive.confirm() and not inactive.skip() and invalid.export_data() == before, "Recruit actions reject wrong phase without side effects " + str(phase))
	var empty := state_at_recruit()
	var empty_model := Model.new(empty, Generator.new([], []))
	suite.check(empty_model.begin_node() and not empty_model.get_offer().error.is_empty() and empty_model.skip() and empty.party_members.size() == 2, "Content failure remains finite and supports safe Skip")
	var entered: int = 0
	var completed: int = 0
	var confirms: int = 0
	var skips: int = 0
	for value: int in 100:
		var sample := state_at_recruit(value)
		var session := Model.new(sample)
		if session.begin_node(): entered += 1
		var offer := session.get_offer()
		var success: bool
		if value % 2 == 0:
			success = session.choose_candidate(offer.candidates[0].candidate_id) and session.cancel() and session.get_offer() == offer and session.choose_candidate(offer.candidates[0].candidate_id) and session.confirm()
			if success: confirms += 1
		else:
			success = session.skip()
			if success: skips += 1
		if success and sample.complete_route_node(session.last_change) and sample.transition_to(State.RunPhase.ROUTE_SELECTION): completed += 1
		suite.check(success and not session.confirm() and not session.skip() and sample.recruitment_history.size() == 1, "Actual model entry and completion remain one-shot seed " + str(value))
		if value % 10 == 0: await suite.process_frame
	suite.check(entered == 100 and completed == 100 and confirms == 50 and skips == 50, "Stress records 100 successful Recruit node entries/exits including 50 confirm/cancel and 50 skip paths")
	suite.ecosystem_observations["recruitment_model"] = {"actual_node_entries": entered, "actual_node_completions": completed, "actual_confirms": confirms, "actual_skips": skips, "source": "CONTROLLED_MODEL_PROGRESSION"}

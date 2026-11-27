extends "res://tests/stage14b_full_campaign_restore_checks.gd"

const Opportunities = preload("res://run/recruitment_opportunity_model.gd")


func _run() -> void:
	for kind: int in [4, 5, 6]:
		await _open_room(kind)
		var source: Dictionary = Opportunities.current(screen.run_state)
		if kind == 4:
			check(screen.battle != null and screen.battle.rescue_objective != null, "Rescue room contains actual guarding encounter and prisoner view")
			check(screen.battle.player_units.size() == 2 and screen.run_state.party_members.size() == 2 and not source.eligibility, "Prisoner is not a Run member or active party operator before success")
			check(not screen._begin_opportunity(), "Cannot claim rescue without objective success")
			check(await _checkpoint(), "Active rescue objective survives full battle restore")
			source = Opportunities.current(screen.run_state)
			var helper := CampaignFixture.new()
			await _managed_battle(helper)
			check(screen.run_state.run_phase == screen.run_state.RunPhase.RECRUITMENT and source.eligibility and source.rescue_result.succeeded, "Real guard defeat opens common recruitment confirmation")
		else:
			if kind == 5: check(screen.choose_event("INVITE_COMPANION"), "Generated event enters invitation through original Event model")
			else: check(screen.choose_shop_product("HIRE_COMPANION"), "Actual shop offers paid companionship outside dog item stock")
		check(await _checkpoint(), "Source candidate cache and confirmation phase restore without reroll")
		source = Opportunities.current(screen.run_state)
		var plan: Dictionary = screen.recruitment_model.get_offer()
		check(plan.candidates.size() == (1 if kind == 4 else 3), "Rescue offers actual prisoner; other sources retain original candidate generation")
		var supply: Dictionary = screen.run_state.supply.export_data()
		check(screen.select_recruit_candidate(plan.candidates[0].candidate_id) and screen.cancel_recruitment(), "Selecting and canceling invitation does not commit")
		check(screen.run_state.supply.export_data() == supply and screen.recruitment_model.get_offer() == plan, "Cancel preserves resources and exact candidate cache")
		check(screen.select_recruit_candidate(plan.candidates[0].candidate_id) and screen.confirm_recruitment() and not screen.confirm_recruitment(), "All sources share exactly-once formal recruitment commit")
		check(screen.run_state.party_members.size() == 3 and screen.run_state.living_members().size() == 3, "One invitation creates one independent Run Member")
		var member: RefCounted = screen.run_state.party_members[-1]
		check(member.current_hp == member.stats_snapshot.max_hp and member.injuries.is_empty() and member.current_stress == 0 and member.source == source.source_type, "New companion starts with own normal-template state and source")
		check(screen.run_state.supply.food == supply.food - int(source.cost.food) and screen.run_state.supply.currency == supply.currency - int(source.cost.currency), "Final confirmation charges exact source cost once")
		check(source.completed and source.recruitment_result.run_member_id == member.run_member_id and screen.ownership.owns(member.template_id), "Opportunity result synchronizes original Kennel ownership")
		check(screen.finish_utility_node(), "Common invitation returns through original room workflow")
		if kind == 6: check(screen.run_state.run_phase == screen.run_state.RunPhase.REST_NODE and screen.finish_utility_node(), "Shop returns to browsing and then closes normally")
		check(screen.run_state.run_phase == screen.run_state.RunPhase.ROUTE_SELECTION, "Resolved source returns to reachable map")
		screen.shutdown(); screen.free(); screen = null
		await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Dynamic recruitment lifecycle releases every scene node")
	_finish()


func _open_room(kind: int, suffix: String = "") -> void:
	sandbox = report_path.get_base_dir().path_join(("source-%d" % kind) + suffix)
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Source fixture uses legal configured Build")
	screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()), "Formal deep campaign creates recruitment opportunities")
	var state: RefCounted = screen.run_state
	var target: String = ""
	for id: String in state.route_graph.nodes:
		if state.route_graph.get_node(id).node_type == kind: target = id; break
	var fixture := preload("res://tests/stage14b_transaction_restore_checks.gd").new()
	var path: Array[String] = []
	for id: String in state.route_graph.layers[0]:
		path = fixture._path_to(state.route_graph, id, target)
		if not path.is_empty(): break
	fixture.free()
	check(not path.is_empty(), "Each source lies on an existing connected route")
	for id: String in path:
		check(state.select_route_node(id), "Controlled source fixture follows existing map edge")
		if id != target:
			state.route_graph.complete_current_node()
			state.run_phase = state.RunPhase.ROUTE_SELECTION
	state.supply.grant("SOURCE_FIXTURE", "CONTROLLED_FIXTURE", 0, 10)
	check(screen._open_selected_room({}), "Formal controller opens actual selected source")
	if screen.battle != null:
		screen.battle.enemy_turn_delay = 60.0
		ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
		await _stable(screen.battle)
	await _settle()

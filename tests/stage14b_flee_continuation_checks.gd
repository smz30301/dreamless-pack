extends "res://tests/stage14b_mental_checks.gd"


func _run() -> void:
	for abandon: bool in [false, true]:
		sandbox = report_path.get_base_dir().path_join("abandon" if abandon else "victory")
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
		preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["heavy_blow", "arcane_bolt", ""]]
		check(not screen.builds.save_preset(preset).is_empty(), "Controlled continuation uses a legal researched Build")
		screen._refresh_build_setup()
		check(screen.start_run(42, screen.setup_ui.get_members()), "Start formal flee continuation Campaign")
		var helper := CampaignFixture.new()
		var route: Array[String] = []
		for id: String in screen.run_state.route_graph.layers[0]:
			route = helper.path(screen.run_state.route_graph, id, false)
			if not route.is_empty(): break
		await helper.visit(self, screen, route[0])
		ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
		screen.battle.player_units[0].add_stress(6)
		await _stable(screen.battle)
		if abandon:
			check(screen.request_abandon() and screen.confirm_abandon(), "Abandon remaining battle through original terminal command")
			check(screen.run_state.run_outcome == "ABANDONED" and screen.run_state.party_members[0].departure_reason == "FLED", "Abandon cannot rewrite committed flee as death or dismissal")
		else:
			await helper.battle(self, screen)
			check(screen.validation_error.is_empty() and screen.run_state.completed_battles[0].result_type == "VICTORY", "Remaining member can win after teammate flees")
			check(screen.run_state.party_members[0].battles_survived == 0 and screen.run_state.party_members[1].battles_survived == 1, "Fled member does not receive active survivor count")
			await helper.visit(self, screen, route[1])
			await helper.utility(self, screen, screen.run_state.route_graph.get_node(route[1]), false, false)
			var required: Dictionary = screen.run_state._ration_payment(route[2], null)
			check(required.get("required") == 1, "Subsequent movement consumes food only for remaining active member")
			await helper.visit(self, screen, route[2])
			check(screen.battle.player_units.size() == 1 and screen.battle.run_initial_members.size() == 1, "Next encounter deploys no fled member")
			check(screen.request_abandon() and screen.confirm_abandon(), "Controlled continuation closes through original abandon command")
		check(not screen._summary_pending and screen.run_store.inspect().get("status") == "CLOSED", "Partial flee terminal archive finalizes")
		var history: Dictionary = screen.ownership.state_data().character_history
		check(history.DOG_A.get("fled", 0) == 1 and history.DOG_A.deaths == 0 and history.DOG_A.dismissed == 0, "Both victory and abandon retain exact FLED kennel outcome")
		screen.shutdown(); screen.free(); screen = null
		await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Partial flee continuation leaves no orphan nodes")
	_finish()

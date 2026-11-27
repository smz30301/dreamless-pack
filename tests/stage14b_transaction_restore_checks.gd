extends "res://tests/stage14b_campaign_restore_checks.gd"


func _run() -> void:
	root.size = Vector2i(1152, 648)
	for kind: int in [1, 4, 6]:
		sandbox = report_path.get_base_dir().path_join("isolated-%d" % kind)
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		check(screen.start_run(4242, screen.setup_ui.get_members()), "Start isolated transaction fixture")
		var state: RefCounted = screen.run_state
		if kind == 4:
			# Preserve the pre-source recruitment checkpoint as a legacy-rule compatibility case.
			state.survival_rules_version = 2
			state.recruit_opportunities.clear()
		var target: String = ""
		for id: String in state.route_graph.nodes:
			if state.route_graph.get_node(id).node_type == kind: target = id; break
		var path: Array[String] = []
		for id: String in state.route_graph.layers[0]:
			path = _path_to(state.route_graph, id, target)
			if not path.is_empty(): break
		check(not path.is_empty(), "Controlled transaction fixture uses an existing connected path")
		for id: String in path:
			check(state.select_route_node(id), "Fixture enters existing room")
			if id != target:
				check(state.route_graph.complete_current_node(), "Controlled fixture closes preceding graph room without claiming a combat sample")
				state.run_phase = state.RunPhase.ROUTE_SELECTION
		check(screen._open_selected_room({}), "Actual controller initializes selected utility room")
		if kind == 1:
			check(screen.choose_rest_option("FORAGE"), "Camp action committed before checkpoint")
		elif kind == 4:
			var plan: Dictionary = screen.recruitment_model.get_offer()
			check(screen.select_recruit_candidate(plan.candidates[0].candidate_id), "Recruitment awaits confirmation before checkpoint")
		else:
			state.supply.grant("TEST_CURRENCY", "CONTROLLED_FIXTURE", 0, 10)
			check(screen.choose_shop_product("FOOD_PACK"), "Shop purchase awaits confirmation before checkpoint")
		await _settle()
		check(screen.save_checkpoint(), "Pending or committed utility checkpoint saved: " + screen.save_error)
		var before: Dictionary = Snapshot.capture_controller(screen)
		await _reopen()
		check(screen.continue_saved_run(), "Fresh controller restores utility transaction")
		await _settle()
		check(Snapshot.capture_controller(screen) == before, "Opening utility restore neither commits nor regenerates a transaction")
		if kind == 1:
			check(screen.node_ui.is_visible_in_tree() and not screen.node_ui.next_button.disabled, "Restored camp result offers continuation")
			check(not screen.choose_rest_option("FORAGE"), "Restored committed camp cannot duplicate food")
		elif kind == 4:
			check(screen.recruitment_ui.is_visible_in_tree() and not screen.recruitment_ui.confirm_button.disabled, "Restored recruitment confirmation is visible")
			check(screen.confirm_recruitment() and not screen.confirm_recruitment(), "Recruitment commits exactly once after restore")
			check(screen.run_state.living_members().size() == 3, "One restored recruitment creates one new member")
		else:
			check(screen.shop_ui.is_visible_in_tree() and not screen.shop_ui.confirm_button.disabled, "Restored purchase confirmation is visible")
			var currency: int = screen.run_state.supply.currency
			check(screen.confirm_shop_purchase() and not screen.confirm_shop_purchase(), "Purchase commits exactly once after restore")
			check(screen.run_state.supply.currency == currency - 2, "Restored purchase charges the original quote once")
		screen.shutdown(); screen.free(); screen = null
		await process_frame
	await _terminal_retry()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Transaction restore leaves no orphan nodes")
	_finish()


func _terminal_retry() -> void:
	sandbox = report_path.get_base_dir().path_join("terminal")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Start terminal journaling fixture")
	await _settle()
	check(screen.save_checkpoint(), "Persist last active checkpoint")
	var token: String = screen.meta_run_token
	screen.run_store.fault_at = "before_write"
	check(screen.request_retreat() and screen.confirm_retreat(), "Retreat commits Run terminal state")
	check(screen._summary_pending and screen.meta.reward(token).is_empty() and not screen.ownership.store.state.data.kennel_data.processed_runs.has(token), "Journal write failure blocks both permanent ledgers")
	screen.run_store.fault_at = ""
	screen._show_summary()
	check(not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Retry archives Meta and kennel before closing active slot")
	var permanent: Dictionary = screen.meta.state_data()
	screen._show_summary()
	check(screen.meta.state_data() == permanent, "Duplicate summary does not duplicate permanent rewards or kennel history")
	screen.shutdown(); screen.free(); screen = null
	await process_frame


func _path_to(graph: RefCounted, current: String, target: String) -> Array[String]:
	if current == target: return [current]
	if current == "END": return []
	for next: String in graph.get_node(current).next_node_ids:
		var rest := _path_to(graph, next, target)
		if not rest.is_empty():
			var path: Array[String] = [current]
			path.append_array(rest)
			return path
	return []

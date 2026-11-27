extends "res://tests/stage14b_dynamic_recruitment_checks.gd"

var source_counts: Dictionary = {"RESCUE": 0, "EVENT": 0, "SHOP": 0}
var replacements: int = 0


func _run() -> void:
	sandbox = report_path.get_base_dir().path_join("integrated-campaign")
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Integration uses legal existing Build")
	screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()), "Integration starts formal deep Campaign")
	check(screen.run_state.supply.grant("INTEGRATION_RESOURCES", "CONTROLLED_FIXTURE", 60, 30), "Controlled integration fixture funds source coverage without changing prices")
	var helper := CampaignFixture.new()
	for chapter: int in [1, 2, 3]:
		var route: Array[String] = []
		for id: String in screen.run_state.route_graph.layers[0]:
			route = _source_route(screen.run_state.route_graph, id, chapter)
			if not route.is_empty(): break
		check(route.size() == 6, "Integration follows full connected chapter including required source")
		if route.is_empty(): _finish_integration(); return
		for id: String in route:
			await helper.visit(self, screen, id)
			var node: RefCounted = screen.run_state.route_graph.get_node(id)
			if is_instance_valid(screen.battle):
				ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0]); await _stable(screen.battle)
				if not await _checkpoint(): _finish_integration(); return
				await _managed_battle(helper)
			if screen.run_state.run_phase == screen.run_state.RunPhase.RECRUITMENT:
				await _accept()
			elif node.node_type == 5:
				check(screen.choose_event("INVITE_COMPANION"), "Complete Campaign uses actual event invitation")
				await _accept()
			elif node.node_type == 6:
				check(screen.choose_shop_product("HIRE_COMPANION"), "Complete Campaign uses actual paid shop invitation")
				await _accept()
				check(screen.finish_utility_node(), "Resolved shop source returns through normal shop exit")
			elif screen.run_state.run_phase == screen.run_state.RunPhase.REST_NODE:
				await helper.utility(self, screen, node, false, false)
			if screen.run_state.run_outcome != "IN_PROGRESS": break
			if not await _checkpoint(): _finish_integration(); return
		check(screen.validation_error.is_empty(), "Integrated chapter has no persistence error")
		if chapter < 3: await helper.continue_next(self, screen)
	check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.campaign.current_chapter == 3, "Integrated sources and replacements complete actual standard Campaign")
	check(source_counts.RESCUE >= 2 and source_counts.EVENT >= 1 and source_counts.SHOP >= 1 and replacements >= 1, "Complete Campaign covers every source plus full-party replacement")
	check(not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Integrated victory archives and closes once")
	var text: String = screen.result_ui.summary_label.text
	for label: String in ["救援同行", "事件邀请", "旅商雇佣", "同行消耗"]:
		check(text.contains(label), "Summary identifies real recruitment source and cost: " + label)
	check(not text.contains("招募节点三选一"), "Formal source Summary has no generic recruitment-node text")
	check(text.contains("已完成战斗：%d（" % screen.run_state.completed_battles.size()), "Source Campaign Summary uses actual battle count without a fixed optional-room denominator")
	var permanent: Dictionary = screen.meta.state_data()
	screen._show_summary(); screen._show_summary()
	check(screen.meta.state_data() == permanent, "Integrated Summary cannot repeat ownership or history")
	await _capture_ui("integrated-summary", [screen.result_ui.restart_button, screen.result_ui.new_run_button])
	_finish_integration()


func _source_route(graph: RefCounted, id: String, chapter: int) -> Array[String]:
	if id == "END": return []
	var node: RefCounted = graph.get_node(id)
	var wanted: Dictionary = {1: 4, 3: 4, 4: 1} if chapter == 1 else {1: 5, 3: 6, 4: 7}
	if wanted.has(node.layer_index) and node.node_type != wanted[node.layer_index]: return []
	if node.node_type == 8: return [id]
	for next: String in node.next_node_ids:
		var rest := _source_route(graph, next, chapter)
		if not rest.is_empty():
			var result: Array[String] = [id]; result.append_array(rest); return result
	return []


func _accept() -> void:
	check(await _checkpoint(), "Open source survives exact restore before choosing")
	var source: Dictionary = Opportunities.current(screen.run_state)
	var plan: Dictionary = screen.recruitment_model.get_offer()
	check(not plan.candidates.is_empty(), "Integrated source has cached legal candidate")
	if plan.candidates.is_empty(): return
	check(screen.select_recruit_candidate(plan.candidates[0].candidate_id), "Integrated source selects existing candidate")
	var full: bool = screen.run_state.living_members().size() == 4
	if full:
		check(screen.select_dismissed_member(screen.run_state.active_party_member_ids[-1]), "Integrated full party selects distinct old member")
		check(await _checkpoint(), "Full-party comparison and pending dismissal survive exact restoration")
	check(screen.confirm_recruitment(), "Integrated source confirms original recruitment transaction")
	source_counts[source.source_type] += 1
	replacements += 1 if full else 0
	check(await _checkpoint(), "Paid source result and old member archive survive exact restoration")
	check(screen.finish_utility_node(), "Integrated source result returns through formal workflow")


func _finish_integration() -> void:
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Integrated source Campaign releases all nodes")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "source_counts": source_counts,
		"replacements": replacements, "restoration_points": restored_points, "scope": "CONTROLLED_COMPLETE_SOURCE_CAMPAIGN", "natural_campaign_samples": 0}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result)); quit(0 if failures.is_empty() else 1)

extends "res://tests/stage14b_dynamic_recruitment_checks.gd"

var scenario: String = ""
var action: String = ""
var proof: Dictionary = {}


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
		if argument.begins_with("--action="): action = argument.trim_prefix("--action=")
		if argument.begins_with("--scenario="): scenario = argument.trim_prefix("--scenario=")
	if sandbox.is_empty() or action not in ["create", "resume"] or scenario not in ["A", "B", "C", "D", "E", "F", "G", "H", "I", "J"]:
		check(false, "Explicit isolated scenario arguments required"); _finish(); return
	DirAccess.make_dir_recursive_absolute(sandbox)
	if action == "create": await _create_scenario()
	else: await _resume_scenario()
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Independent scenario releases all scene nodes")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "scenario": scenario,
		"action": action, "scope": "CONTROLLED_INDEPENDENT_PROCESS_SCENARIO", "natural_play_samples": 0}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result)); quit(0 if failures.is_empty() else 1)


func _start_scenario() -> void:
	screen = _fresh()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	check(not screen.builds.save_preset(preset).is_empty(), "Scenario uses existing legal Build")
	screen._refresh_build_setup()
	check(screen.start_run(42, screen.setup_ui.get_members()), "Scenario starts formal survival Campaign")
	await _settle()
	await _capture_ui("campaign-start", [screen.save_button])


func _create_scenario() -> void:
	await _start_scenario()
	match scenario:
		"A": await _chapter(false, "partial")
		"B":
			await _first_battle()
			await _real_actions()
		"C":
			await _chapter(false, "boss-entry")
			await _capture_ui("boss-phase1", [screen.save_button])
			var engine: Node = screen.battle
			var target: Node = engine.boss_runtime.carrier()
			var helper := CampaignFixture.new()
			var hits := 0
			while target.is_alive() and engine.boss_runtime.phase.current_phase == 1 and hits < 20:
				if not await helper.combat.hit(self, engine, target): break
				hits += 1
			check(target.is_alive() and engine.boss_runtime.phase.current_phase == 2, "Independent Boss checkpoint reaches phase two through actual skill damage")
			await _calm_party(engine)
			ForceTurn.new().force_turn(engine, engine.player_units[0])
			await _stable(engine)
		"D":
			await _walk_to_rescue()
			await _capture_ui("rescue-entry", [screen.save_button])
			await _managed_battle(CampaignFixture.new())
			check(screen.run_state.run_phase == screen.run_state.RunPhase.RECRUITMENT, "Rescue victory awaits invitation before independent restart")
		"E":
			await _walk_to_shop()
			check(screen.choose_shop_product("HIRE_COMPANION"), "Scenario opens actual shop invitation")
			await _accept_source()
		"F":
			await _first_battle()
			var actor: Node = screen.battle.player_units[0]
			actor.take_damage(actor.hp - 2)
			await _managed_battle(CampaignFixture.new())
			check(not screen.run_state.party_members[0].injuries.is_empty(), "Actual post-battle persistence records controlled low-HP injury")
			await _chapter(false, "next-battle")
			actor = screen.battle.player_units[0]
			ForceTurn.new().force_turn(screen.battle, actor)
			actor.add_stress(6, "CONTROLLED_SCENARIO")
			await _stable(screen.battle)
			check(screen.run_state.party_members[0].departure_reason == "FLED", "Actual breakdown records FLED before independent restart")
		"G", "H":
			for chapter: int in [1, 2, 3]:
				await _chapter(scenario == "H")
				if chapter < 3:
					check(screen.continue_chapter(), "Scenario advances completed chapter")
					await _capture_ui("chapter%d-map" % (chapter + 1), [screen.save_button])
			if scenario == "H":
				check(screen.enter_secret_chapter(), "Actual paid clues unlock hidden fourth chapter")
			else:
				check(screen.run_state.run_outcome == "VICTORY" and screen.claim_meta_reward(screen.meta_run_token), "Standard Campaign finishes and claims actual Research reward")
		"I": pass
		"J":
			await _first_battle()
			check(screen.save_checkpoint(), "Control trace stores pre-action branch point")
			await _real_actions()
			proof = {"expected": Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle)), "meta": screen.meta.state_data()}
			_write_proof(); return
	if not screen._is_finished():
		await _settle()
		check(screen.save_checkpoint(), "Create process persists complete business checkpoint: " + screen.save_error)
	proof = {"snapshot": Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {}),
		"meta": screen.meta.state_data(), "token": screen.meta_run_token}
	_write_proof()
	await _capture_ui("scenario-%s-saved" % scenario, [screen.save_button] if not screen._is_finished() else [])
	if scenario == "I":
		var record: Dictionary = screen.run_store.inspect()
		var damaged := FileAccess.open(screen.run_store.directory.path_join("%020d.json" % (int(record.sequence) + 1)), FileAccess.WRITE)
		damaged.store_string("{controlled-corrupt-generation"); damaged.close()


func _resume_scenario() -> void:
	var file := FileAccess.open(sandbox.path_join("proof.json"), FileAccess.READ)
	if file == null: check(false, "Independent create-process proof exists"); return
	proof = Codec.new().decode(JSON.parse_string(file.get_as_text())); file.close()
	screen = _fresh()
	await _capture_ui("continue-entry", [screen.continue_button])
	if scenario == "G":
		check(screen.run_store.inspect().status == "CLOSED" and screen.continue_button.disabled, "Finalized Campaign cannot resume as an active Run")
		check(screen.meta.state_data() == proof.meta and not screen.claim_meta_reward(proof.token), "New process cannot claim Research or kennel history twice")
		return
	if scenario == "I":
		check(screen.run_store.inspect().is_empty() and not screen.continue_saved_run(), "Corrupt latest generation cannot be silently loaded")
		await _capture_ui("corrupt-checkpoint", [screen.recover_dialog.get_ok_button(), screen.recover_dialog.get_cancel_button()])
		screen.recover_dialog.hide()
	check(screen.continue_saved_run(scenario == "I"), "New independent process restores scenario: " + scenario)
	await _settle()
	if scenario != "J":
		var live := Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
		check(live == proof.snapshot and screen.meta.state_data() == proof.meta, "Independent restart restores exact business data and preserves current Meta")
	await _capture_ui("scenario-%s-restored" % scenario, [screen.save_button])
	match scenario:
		"A":
			await _chapter(false)
			check(screen.continue_chapter() and screen.run_state.campaign.current_chapter == 2, "Resumed partial first chapter defeats real Boss and enters Chapter2")
		"B":
			var turn: int = screen.battle.turn_serial
			screen.battle._on_end_turn_pressed(); await _stable(screen.battle)
			check(screen.battle.turn_serial > turn and screen.battle.deck.validate_deck_integrity(), "Resumed moved/card-played Battle continues real turns and card identity")
		"C":
			check(screen.battle.boss_runtime.phase.current_phase == 2, "Independent process resumes Boss phase two")
			await _calm_party(screen.battle)
			await CampaignFixture.new().defeat(self, screen.battle)
			await wait13b(func() -> bool: return screen.battle == null, "Resumed Boss genuinely defeated")
			check(screen.run_state.completed_battles.back().result_type == "VICTORY" and screen.run_state.campaign.current().status == "CLEARED", "Resumed phase-two Boss completes original chapter once")
			check(screen.continue_chapter(), "Resumed Boss clear leaves chapter screen through its normal continue action")
		"D":
			await _accept_source(); check(screen.finish_utility_node(), "Restored rescue invitation joins exact prisoner")
			await _chapter(false, "D")
			check(screen.continue_chapter(), "Rescued party reaches second chapter")
			await _chapter(false, "replacement")
			check(screen.run_state.living_members().size() == 4 and screen.run_state.party_members.size() == 5 and screen.run_state.party_members[3].departure_reason == "DISMISSED", "Independent rescue continuation reaches actual four-member replacement")
		"E":
			var currency: int = screen.run_state.supply.currency
			var stock: Dictionary = screen.run_state.shop_inventories.duplicate(true)
			check(not screen.confirm_recruitment() and screen.finish_utility_node(), "Restored paid companion cannot be accepted again and returns to shop")
			check(not screen.choose_shop_product("HIRE_COMPANION") and screen.run_state.supply.currency == currency and screen.run_state.shop_inventories == stock, "Paid shop source retains exact balance and goods stock without free repeat")
		"F":
			var member: RefCounted = screen.run_state.party_members[0]
			check(member.departure_reason == "FLED" and not member.is_active and member.is_alive and not member.injuries.is_empty(), "Independent restart retains injury plus living FLED archive")
			check(screen.battle.player_units.size() == 1 and screen.run_state.flee_history.size() == 1, "Fled member stays outside occupancy and active party")
		"H":
			check(screen.run_state.campaign.current_chapter == 4, "Independent restart resumes hidden chapter graph")
			await _chapter(true)
			check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.campaign.final_ending == "SECRET_VICTORY", "Resumed hidden chapter defeats actual Boss and completes hidden ending")
		"I": check(screen.meta.state_data() == proof.meta, "Explicit corrupt-file recovery never replaces permanent Meta")
		"J":
			await _real_actions()
			var actual := Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
			check(actual == proof.expected, "Continuous trace and saved/restored trace match after identical real movement/card commands")
	if not screen._is_finished():
		check(screen.request_abandon() and screen.confirm_abandon(), "Resumed scenario closes through original abandon command")
	check(not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Scenario terminal journal and permanent archives finalize once")


func _first_battle() -> void:
	var helper := CampaignFixture.new()
	var route := _route(false)
	await helper.visit(self, screen, route[0])
	ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
	await _stable(screen.battle)


func _route(clues: bool, mode: String = "") -> Array[String]:
	var helper := CampaignFixture.new()
	for id: String in screen.run_state.route_graph.layers[0]:
		var path: Array[String] = _d_route(screen.run_state.route_graph, id) if mode == "D" else helper.path(screen.run_state.route_graph, id, clues, false, screen.run_state.campaign.current_chapter)
		if not path.is_empty(): return path
	return []


func _d_route(graph: RefCounted, id: String) -> Array[String]:
	if id == "END": return []
	var node: RefCounted = graph.get_node(id)
	var wanted := {1: 4, 3: 6, 4: 7}
	if wanted.has(node.layer_index) and node.node_type != wanted[node.layer_index]: return []
	if node.node_type == 8: return [id]
	for next: String in node.next_node_ids:
		var rest := _d_route(graph, next)
		if not rest.is_empty():
			var path: Array[String] = [id]; path.append_array(rest); return path
	return []


func _chapter(clues: bool, stop: String = "") -> void:
	var helper := CampaignFixture.new()
	var route := _route(clues, stop)
	# Replacement scenario chooses the Event branch in Chapter2 rather than the default camp.
	if stop == "replacement":
		for id: String in screen.run_state.route_graph.layers[0]:
			route = helper.path(screen.run_state.route_graph, id, true, false, 2)
			if not route.is_empty(): break
	check(not route.is_empty(), "Scenario has a connected actual chapter route")
	for id: String in route:
		if screen.run_state.route_graph.completed_node_ids.has(id): continue
		await helper.visit(self, screen, id)
		var node: RefCounted = screen.run_state.route_graph.get_node(id)
		if is_instance_valid(screen.battle):
			ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0]); await _stable(screen.battle)
			if stop == "next-battle" or (stop == "boss-entry" and node.node_type == 8): return
			await _managed_battle(helper)
		elif stop == "D" and node.node_type == 6:
			check(screen.choose_shop_product("HIRE_COMPANION"), "Rescue continuation pays actual shop source")
			await _accept_source(); check(screen.finish_utility_node(), "Shop source returns to original stock")
			check(screen.finish_utility_node(), "Shop room exits normally")
		elif stop == "replacement" and node.node_type == 5:
			check(screen.choose_event("INVITE_COMPANION"), "Restored rescue party opens actual event replacement")
			await _accept_source(); return
		else: await helper.utility(self, screen, node, clues, false)
		if stop == "partial" and node.layer_index == 1: return
		if screen.run_state.run_outcome != "IN_PROGRESS": return


func _walk_to_rescue() -> void:
	check(screen.run_state.supply.grant("SCENARIO_D", "CONTROLLED_FIXTURE", 60, 30), "Controlled source scenario funds later full-party replacement")
	var route := _route(false, "D")
	var helper := CampaignFixture.new()
	await helper.visit(self, screen, route[0]); await _managed_battle(helper)
	await helper.visit(self, screen, route[1])
	ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0]); await _stable(screen.battle)


func _walk_to_shop() -> void:
	check(screen.run_state.supply.grant("SCENARIO_E", "CONTROLLED_FIXTURE", 60, 30), "Controlled shop scenario funds exact paid transaction")
	var helper := CampaignFixture.new()
	var route := _route(false, "D")
	for id: String in route:
		await helper.visit(self, screen, id)
		var node: RefCounted = screen.run_state.route_graph.get_node(id)
		if node.node_type == 6: return
		if is_instance_valid(screen.battle):
			await _managed_battle(helper)
			if screen.run_state.run_phase == screen.run_state.RunPhase.RECRUITMENT:
				check(screen.skip_recruitment() and screen.finish_utility_node(), "Shop scenario declines rescued companion without payment")
		else: await helper.utility(self, screen, node, false, false)


func _accept_source() -> void:
	var plan: Dictionary = screen.recruitment_model.get_offer()
	check(screen.select_recruit_candidate(plan.candidates[0].candidate_id), "Scenario selects original cached companion")
	if screen.run_state.living_members().size() == 4: check(screen.select_dismissed_member(screen.run_state.active_party_member_ids[-1]), "Scenario selects full-party dismissal target")
	check(screen.confirm_recruitment(), "Scenario confirms actual paid/join/replacement transaction")
	await _settle()


func _real_actions() -> void:
	var engine: Node = screen.battle
	var actor: Node = engine.player_units[0]
	ForceTurn.new().force_turn(engine, actor); await _stable(engine)
	var before: Vector2i = actor.hex_coordinate
	engine.handle_hex_click(before)
	var moved := false
	for coordinate: Vector2i in engine.movement_range:
		if coordinate != before and not engine.grid.is_hazard(coordinate):
			var ap: int = actor.ap
			engine.handle_hex_click(coordinate); await _settle()
			moved = actor.hex_coordinate == coordinate and actor.ap == ap - 1; break
	check(moved, "Scenario performs real legal movement with AP payment")
	var played := false
	for card: RefCounted in engine.deck.hand.duplicate():
		var targets: Array = engine.get_valid_card_targets(card.data, actor)
		if targets.is_empty(): continue
		engine.select_card(card)
		if engine.play_selected_card(targets[0]): played = true; break
	check(played, "Scenario plays an existing physical card through actual effect/AP/deck pipeline")
	await _stable(engine)
	await _capture_ui("player-move-and-card", [screen.save_button])


func _write_proof() -> void:
	var file := FileAccess.open(sandbox.path_join("proof.json"), FileAccess.WRITE)
	check(file != null, "Independent process proof file can be written")
	if file != null: file.store_string(JSON.stringify(Codec.new().encode(proof))); file.close()

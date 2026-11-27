extends RefCounted

const Scene = preload("res://scenes/campaign_run.tscn")
const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Combat = preload("res://tests/stage14a_combat_fixture.gd")
var combat := Combat.new()
var ui_operations: int = 0
var battle_count: int = 0
var scenario_name: String = ""
var wait_origin: int = 0
var skill_origin: int = 0


func fresh(suite: Variant, name: String, seed_value: int = 42, start: bool = true) -> Variant:
	scenario_name = name
	ui_operations = 0
	battle_count = 0
	wait_origin = int(suite.observations14.get("animation_wait_usec", 0))
	skill_origin = int(suite.observations14.get("skill_commands", 0))
	if is_instance_valid(suite.run_screen): suite.run_screen.shutdown(); suite.run_screen.free()
	var screen: Variant = Scene.instantiate()
	screen.meta_save_path = suite.sandbox_path + name + ".json"
	screen.sample_kind = "CONTROLLED"
	screen.animation_settings.skip_animations = true
	suite.root.add_child(screen)
	suite.current_scene = screen
	suite.run_screen = screen
	await suite.frames13b()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
	suite.check(not screen.builds.save_preset(preset).is_empty(), "Campaign fixture saves a legal initial-pool Build through the actual Meta service")
	screen._refresh_build_setup()
	if not start: return screen
	suite.check(screen.start_run(seed_value, screen.setup_ui.get_members()), "Formal Campaign entry starts with kennel ownership and fixed Build permissions")
	await suite.frames13b()
	suite.check(screen.run_state.route_profile == Data.Profile.ROUTE_PROFILE_CAMPAIGN_V4 and screen.run_state.campaign.current_chapter == 1, "Formal entry uses Campaign V4 and first chapter")
	return screen


func visit(suite: Variant, screen: Variant, id: String) -> void:
	suite.check(screen.select_route_node(id), "Formal Campaign follows a real route edge: " + id)
	ui_operations += 1
	if screen.ration_model.pending():
		for member_id: String in screen.run_state.active_party_member_ids.slice(0, screen.run_state.supply.food): screen.select_ration_member(member_id)
		suite.check(screen.confirm_rations(), "Campaign advances after actual shortage ration selection")
	await suite.wait13b(func() -> bool: return screen.route_ui.active_tween_count() == 0, "Map selection presentation drains before room actions")
	if screen.battle != null:
		screen.battle.enemy_turn_delay = 60.0
		await suite.wait13b(func() -> bool: return not screen.battle.presentation_busy(), "Campaign Battle initializes before controlled actions")


func path(graph: Variant, id: String, clues: bool, full_party: bool = false, chapter: int = 1) -> Array[String]:
	if id == "END": return []
	var node: Variant = graph.get_node(id)
	var wanted: Dictionary
	if chapter == 4:
		wanted = {1: Data.Room.NodeType.EVENT, 2: Data.Room.NodeType.EVENT}
	else:
		wanted = {1: Data.Room.NodeType.EVENT if clues else (Data.Room.NodeType.RECRUIT if full_party else Data.Room.NodeType.REST),
			3: Data.Room.NodeType.RECRUIT if full_party and chapter == 1 else (Data.Room.NodeType.SHOP if full_party else Data.Room.NodeType.CARD_REWARD),
			4: Data.Room.NodeType.ELITE_BATTLE if full_party and chapter > 1 else (Data.Room.NodeType.REST if full_party else Data.Room.NodeType.EVENT)}
	if wanted.has(node.layer_index) and node.node_type != wanted[node.layer_index]: return []
	if node.node_type == Data.Room.NodeType.BOSS_BATTLE: return [id]
	for next_id: String in node.next_node_ids:
		var remaining: Array[String] = path(graph, next_id, clues, full_party, chapter)
		if not remaining.is_empty():
			var result: Array[String] = [id]
			result.append_array(remaining)
			return result
	return []


func chapter(suite: Variant, screen: Variant, clues: bool, full_party: bool = false, captures: bool = false, stop_before_boss: bool = false) -> void:
	var index: int = screen.run_state.campaign.current_chapter
	var selected: Array[String] = []
	for id: String in screen.run_state.route_graph.layers[0]:
		selected = path(screen.run_state.route_graph, id, clues, full_party, index)
		if not selected.is_empty(): break
	suite.check(selected.size() == (4 if index == 4 else 6), "Business route offers the requested complete chapter without bypassing Boss")
	if selected.is_empty(): return
	if captures: await suite.capture("14a-%s-chapter-%d-map" % [scenario_name, index])
	for id: String in selected:
		if stop_before_boss and screen.run_state.route_graph.get_node(id).node_type == Data.Room.NodeType.BOSS_BATTLE: return
		await visit(suite, screen, id)
		var node: Variant = screen.run_state.route_graph.get_node(id)
		if screen.battle != null:
			if captures: await suite.capture("14a-%s-chapter-%d-%s-%d-entry" % [scenario_name, index, "elite" if node.node_type == Data.Room.NodeType.ELITE_BATTLE else ("boss" if node.node_type == Data.Room.NodeType.BOSS_BATTLE else "normal"), node.layer_index])
			await battle(suite, screen)
		else:
			await utility(suite, screen, node, clues, full_party)
		ui_operations += 1
		if screen.run_state.run_outcome != "IN_PROGRESS": break
	if captures and screen.chapter_ui.visible: await suite.capture("14a-%s-chapter-%d-clear" % [scenario_name, index])


func utility(suite: Variant, screen: Variant, node: Variant, clues: bool, full_party: bool) -> void:
	match node.node_type:
		Data.Room.NodeType.REST:
			suite.check(screen.choose_rest_option("FORAGE"), "Existing camp forages once inside Campaign")
		Data.Room.NodeType.EVENT:
			if clues:
				suite.check(screen.choose_event("CAMPAIGN_CLUE"), "Actual event choice commits a paid-pressure hidden clue")
				var count: int = screen.run_state.campaign.clues.size()
				suite.check(not screen.choose_event("CAMPAIGN_CLUE") and screen.run_state.campaign.clues.size() == count, "Repeated clue action cannot duplicate discovery")
			else: suite.check(screen.skip_event(), "Existing safe event exit remains available")
		Data.Room.NodeType.CARD_REWARD:
			var offer: Dictionary = screen.card_reward_model.get_offer()
			if offer.get("ids", []).is_empty(): suite.check(screen.skip_card_reward(), "Unavailable card reward can be skipped")
			else: suite.check(screen.choose_reward_card(offer.ids[0]), "Campaign acquires a legal card into the same shared deck")
		Data.Room.NodeType.RECRUIT:
			if not full_party: suite.check(screen.skip_recruitment(), "Recruitment can be declined without altering party")
			else:
				var offer: Dictionary = screen.recruitment_model.get_offer()
				suite.check(screen.select_recruit_candidate(offer.candidates[0].candidate_id), "Original recruit candidate is selected")
				if screen.run_state.living_members().size() == 4: suite.check(screen.select_dismissed_member(screen.run_state.active_party_member_ids[-1]), "Full-party replacement selects a distinct stable Run Member")
				suite.check(screen.confirm_recruitment(), "Original recruit/replacement commits and synchronizes ownership")
		Data.Room.NodeType.SHOP:
			if screen.run_state.supply.currency >= 2:
				suite.check(screen.choose_shop_product("FOOD_PACK") and screen.confirm_shop_purchase(), "Actual Campaign shop buys food with Run currency")
		Data.Room.NodeType.TRAIT_REWARD:
			suite.check(screen.skip_trait_reward(), "Campaign Trait offer can be skipped")
		_:
			suite.check(false, "Unexpected utility room")
	suite.check(screen.finish_utility_node(), "Completed utility room returns through existing map workflow")


func battle(suite: Variant, screen: Variant) -> void:
	var engine: Variant = screen.battle
	if engine.boss_runtime != null:
		var actor: Variant = engine.boss_runtime.carrier()
		suite.check(await combat.place_player(suite, engine, actor, 2), "Campaign mechanism has a controlled legal target")
		if engine.boss_runtime.config.kind == "BOSS" and engine.boss_runtime.config.chapter_index == 2:
			suite.check(await combat.place_for_ability(suite, engine, actor, "hook"), "Campaign spatial Boss obeys original pull legality")
		await combat.act(suite, engine)
		if engine.boss_runtime.config.kind == "BOSS":
			var hits := 0
			while actor.is_alive() and engine.boss_runtime.phase.current_phase == 1 and hits < 20:
				if not await combat.hit(suite, engine, actor): break
				hits += 1
			suite.check(actor.is_alive() and engine.boss_runtime.phase.current_phase == 2, "Live Campaign Boss reaches phase two from legal skill damage")
			await combat.act(suite, engine)
	else:
		# A no-mechanic battle still uses exactly the original skill and effect pipeline.
		engine.boss_runtime = null
	await defeat(suite, engine)
	await suite.wait13b(func() -> bool: return screen.battle == null, "Battle drains and releases before chapter/reward transition")
	battle_count += 1
	suite.check(screen.validation_error.is_empty(), "Campaign result persistence accepts actual Battle output")
	if screen.run_state.run_phase == Data.State.RunPhase.SKILL_REWARD:
		suite.check(screen.skip_reward() and screen.advance_room(), "Existing skill reward resolves before next Campaign room")


func defeat(suite: Variant, engine: Variant) -> void:
	if engine.boss_runtime != null:
		await combat.defeat_all(suite, engine)
		return
	for target: Node2D in engine.enemy_units.duplicate():
		var hits := 0
		while target.is_alive() and hits < 80:
			if not await combat.hit(suite, engine, target): break
			hits += 1
		suite.check(not target.is_alive(), "Normal Campaign enemy is defeated by legal equipped skills")


func continue_next(suite: Variant, screen: Variant) -> void:
	var state: Variant = screen.run_state
	var party: Array = state.party_member_history
	var deck: Dictionary = state.run_deck_state.export_data()
	var supply: Dictionary = state.supply.export_data()
	var original: Variant = state.route_graph
	var token: String = screen.meta_run_token
	suite.check(screen.meta.reward(token).is_empty() and not screen.result_ui.visible, "Intermediate chapter has no final Summary or permanent reward")
	suite.check(screen.continue_chapter() and not screen.continue_chapter(), "Actual continue advances one chapter and rejects duplicate click")
	suite.check(screen.run_state == state and state.party_member_history == party and state.run_deck_state.export_data() == deck and state.supply.export_data() == supply, "Actual cross-chapter transition preserves complete roster, builds, deck, food and currency")
	suite.check(state.route_graph != original and state.campaign.chapters[state.campaign.current_chapter - 1].graph == original, "Actual transition archives the prior generated graph")


func finish_record(suite: Variant, screen: Variant, label: String, started: int) -> Dictionary:
	var snapshot: Dictionary = screen.summary_data()
	var token: String = screen.meta_run_token
	var reward: Dictionary = screen.meta.reward(token)
	suite.check(screen.result_ui.visible and not reward.is_empty() and reward.statistics.rooms_visited == snapshot.all_visited_node_ids.size(), "Final Summary stages one Campaign-wide reward with all chapter rooms")
	if reward.is_empty(): return {"label": label, "sample_kind": "CONTROLLED", "error": "Final reward missing", "snapshot": snapshot}
	var history: Dictionary = screen.ownership.store.state.export_data().kennel_data.character_history
	for index: int in 3: screen._show_summary()
	suite.check(screen.meta.reward(token) == reward and screen.ownership.store.state.export_data().kennel_data.character_history == history, "Repeated final Summary duplicates neither reward nor kennel history")
	var before: int = screen.meta.research_points()
	suite.check(screen.claim_meta_reward(token) and not screen.claim_meta_reward(token) and screen.meta.research_points() == before + int(reward.research_points), "Campaign-wide Meta award is claimed exactly once")
	return {"label": label, "sample_kind": "CONTROLLED", "controlled_wall_seconds": float(Time.get_ticks_msec() - started) / 1000.0,
		"rooms": snapshot.all_visited_node_ids.size(), "battles": snapshot.completed_battles.size(), "chapter": snapshot.campaign.current_chapter,
		"completed_chapters": snapshot.campaign.completed_chapters, "ending": snapshot.campaign.final_ending,
		"secret_entered": snapshot.campaign.secret_entered, "secret_completed": snapshot.campaign.secret_chapter_completed,
		"clues": snapshot.campaign.secret_clue_count, "elite_count": snapshot.campaign.elite_results.size(), "research_reward": reward.research_points,
		"ui_operations": ui_operations + int(suite.observations14.get("skill_commands", 0)) - skill_origin, "ui_operation_kind": "controlled UI-equivalent flow and skill commands",
		"animation_wait_seconds": float(int(suite.observations14.get("animation_wait_usec", 0)) - wait_origin) / 1000000.0,
		"animation_policy": "Skip in controlled whole Campaign; separate Boss suite verifies 1/2/4/Skip",
		"snapshot": snapshot}


func lose(suite: Variant, screen: Variant) -> void:
	var engine: Variant = screen.battle
	var candidates: Array = engine.enemy_units.filter(func(enemy: Node2D) -> bool: return enemy.enemy_data.enemy_id == "grunt")
	if candidates.is_empty(): candidates = engine.enemy_units.filter(func(enemy: Node2D) -> bool: return engine.boss_runtime == null or not engine.boss_runtime.owns(enemy))
	var attacker: Variant = candidates[0]
	var attempts := 0
	while not engine.player_units.is_empty() and attempts < 100:
		var target: Variant = engine.player_units[0]
		var position := Vector2i(-999, -999)
		for coordinate: Vector2i in engine.grid.cells:
			if not engine.grid.is_blocked(coordinate) and not engine.grid.is_hazard(coordinate) and engine.grid.hex_distance(coordinate, attacker.hex_coordinate) == 1 and engine.grid.has_los(coordinate, attacker.hex_coordinate): position = coordinate; break
		if position != Vector2i(-999, -999): engine._move_actor(target, position)
		await combat.ready(suite, engine)
		engine.initiative_queue.clear()
		engine.initiative_queue.append(Combat.Initiative.new(attacker, engine.round_number))
		for actor: Node2D in engine.player_units + engine.enemy_units:
			if actor != attacker: engine.initiative_queue.append(Combat.Initiative.new(actor, engine.round_number))
		engine.current_turn_index = 0
		engine.battle_state = engine.BattleState.TURN_TRANSITION
		engine.start_current_unit_turn()
		engine._action_in_progress = true
		engine._execute_enemy_intent(attacker, engine.current_enemy_action_snapshot)
		engine._action_in_progress = false
		engine._resolve_battlefield_change()
		attempts += 1
	suite.check(engine.player_units.is_empty(), "Actual legal enemy actions defeat all Campaign members")
	await suite.wait13b(func() -> bool: return screen.battle == null, "Actual defeat drains Battle before final Summary")

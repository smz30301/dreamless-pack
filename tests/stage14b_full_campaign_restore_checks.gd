extends "res://tests/stage14b_campaign_restore_checks.gd"

const CampaignFixture = preload("res://tests/stage14a_campaign_fixture.gd")
const ForceTurn = preload("res://tests/stage12a_result_checks.gd")
var observations14: Dictionary = {}
var restored_points: int = 0
var outcomes: Array[Dictionary] = []


func _run() -> void:
	for secret: bool in [false, true]:
		sandbox = report_path.get_base_dir().path_join("secret" if secret else "standard")
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		screen.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
		var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
		preset.starting_skill_loadouts = [["heavy_blow", "arcane_bolt", ""], ["mend", "calm_rally", ""]]
		check(not screen.builds.save_preset(preset).is_empty(), "Controlled restoration Campaign uses existing legal Build")
		screen._refresh_build_setup()
		check(screen.start_run(42, screen.setup_ui.get_members()), "Start full restoration Campaign")
		var helper := CampaignFixture.new()
		for chapter: int in range(1, 5 if secret else 4):
			check(await _checkpoint(), "Chapter entry restoration succeeds")
			var route: Array[String] = []
			for id: String in screen.run_state.route_graph.layers[0]:
				route = helper.path(screen.run_state.route_graph, id, secret, false, chapter)
				if not route.is_empty(): break
			check(not route.is_empty(), "Full restoration Campaign follows connected real rooms")
			for id: String in route:
				await helper.visit(self, screen, id)
				if is_instance_valid(screen.battle):
					ForceTurn.new().force_turn(screen.battle, screen.battle.player_units[0])
					await _stable(screen.battle)
					if not await _checkpoint(): _finish_full(); return
					screen.battle.enemy_turn_delay = 60.0
					await _managed_battle(helper)
				else:
					if not await _checkpoint(): _finish_full(); return
					var node: RefCounted = screen.run_state.route_graph.get_node(id)
					await helper.utility(self, screen, node, secret, false)
				if screen.run_state.run_outcome != "IN_PROGRESS": break
				if not await _checkpoint(): _finish_full(); return
			if screen.run_state.run_outcome not in ["IN_PROGRESS", "VICTORY"]:
				check(false, "Controlled restoration route ended unexpectedly: " + screen.run_state.run_outcome)
				_finish_full(); return
			if chapter < 3: await helper.continue_next(self, screen)
			elif chapter == 3 and secret:
				check(screen.enter_secret_chapter(), "Restored secret choice enters fourth chapter")
		check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.campaign.secret_chapter_completed == secret, "Restored full Campaign reaches expected final victory")
		check(not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Final checkpoint closes only after permanent ledgers commit")
		var token: String = screen.meta_run_token
		var history: Dictionary = screen.ownership.store.state.export_data().kennel_data.character_history
		check(screen.claim_meta_reward(token), "Restored Campaign reward can be claimed")
		var balance: int = screen.meta.research_points()
		screen._show_summary()
		check(not screen.claim_meta_reward(token) and screen.meta.research_points() == balance and screen.ownership.store.state.export_data().kennel_data.character_history == history, "Restored final summary cannot duplicate reward or kennel history")
		outcomes.append({"ending": screen.run_state.campaign.final_ending, "battles": screen.run_state.completed_battles.size(), "restoration_points_so_far": restored_points})
		screen.shutdown(); screen.free(); screen = null
		await process_frame
	check(outcomes.size() == 2 and restored_points >= 50, "Standard and hidden Campaigns survive repeated restoration")
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Full restored Campaigns release all nodes")
	_finish_full()


func _checkpoint() -> bool:
	await _settle()
	if not screen.save_checkpoint(): check(false, "Full Campaign checkpoint: " + screen.save_error); return false
	var before: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	var permanent: Dictionary = screen.meta.state_data()
	await _reopen()
	if not screen.continue_saved_run(): check(false, "Full Campaign continuation: " + screen.save_status.text); return false
	await _settle()
	var after: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	check(after == before, "Full Campaign checkpoint restores exactly without reroll or replay")
	check(screen.meta.state_data() == permanent, "Active restoration cannot change current Meta")
	if after != before:
		for key: String in before:
			if before[key] != after.get(key): print("FULL_CAMPAIGN_DIFFERENCE ", key)
		return false
	restored_points += 1
	return true


func frames13b() -> void:
	await _settle()


func wait13b(predicate: Callable, description: String) -> void:
	for frame: int in 3000:
		if predicate.call(): return
		await process_frame
	check(false, description + " timed out")


func _finish_full() -> void:
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures, "restoration_points": restored_points,
		"outcomes": outcomes, "scope": "CONTROLLED_COMPLETE_CAMPAIGNS_WITH_RESTORATION", "natural_campaign_samples": 0}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)


func _calm_party(engine: Node) -> void:
	var caster: Node
	for candidate: Node in engine.player_units:
		if candidate.loadout.active_skill_ids.has("calm_rally"): caster = candidate; break
	if caster == null: return
	var skill: Resource = preload("res://skills/skill_catalog.gd").get_skill("calm_rally")
	for target: Node in engine.player_units.duplicate():
		var attempts: int = 0
		while target.stress > 0 and attempts < 40:
			attempts += 1
			ForceTurn.new().force_turn(engine, caster)
			await _settle()
			if engine.grid.hex_distance(caster.hex_coordinate, target.hex_coordinate) > skill.range:
				for coordinate: Vector2i in engine.grid.cells:
					if not engine.grid.is_blocked(coordinate) and not engine.grid.is_hazard(coordinate) and engine.grid.hex_distance(coordinate, target.hex_coordinate) <= skill.range:
						engine._move_actor(caster, coordinate); break
			if not engine.skill_unavailable_reason(skill).is_empty(): continue
			var before: int = target.stress
			var ap: int = caster.ap
			engine.select_skill(skill)
			check(engine.play_selected_skill(target.hex_coordinate), "Controlled deep-survival Campaign casts existing legal calming skill")
			await _settle()
			check(target.stress < before and caster.ap == ap - skill.ap_cost, "Calming reduces actual Stress and spends AP before further Boss pressure")
		check(target.stress == 0, "Controlled fixture manages mental risk through existing skill commands")


func _managed_battle(helper: RefCounted) -> void:
	var engine: Node = screen.battle
	await _calm_party(engine)
	if engine.boss_runtime != null:
		var actor: Node = engine.boss_runtime.carrier()
		check(await helper.combat.place_player(self, engine, actor, 2), "Campaign mechanism has a controlled legal target")
		if engine.boss_runtime.config.kind == "BOSS" and engine.boss_runtime.config.chapter_index == 2:
			check(await helper.combat.place_for_ability(self, engine, actor, "hook"), "Campaign spatial Boss obeys original pull legality")
		await helper.combat.act(self, engine)
		if engine.boss_runtime.config.kind == "BOSS":
			var hits: int = 0
			while actor.is_alive() and engine.boss_runtime.phase.current_phase == 1 and hits < 20:
				if not await helper.combat.hit(self, engine, actor): break
				hits += 1
			check(actor.is_alive() and engine.boss_runtime.phase.current_phase == 2, "Live Campaign Boss reaches phase two from legal skill damage")
			await _calm_party(engine)
			await helper.combat.act(self, engine)
	await helper.defeat(self, engine)
	await wait13b(func() -> bool: return screen.battle == null, "Battle drains and releases before chapter/reward transition")
	check(screen.validation_error.is_empty(), "Campaign result persistence accepts actual Battle output")
	if screen.run_state.run_phase == screen.run_state.RunPhase.SKILL_REWARD:
		check(screen.skip_reward() and screen.advance_room(), "Existing skill reward resolves before next Campaign room")

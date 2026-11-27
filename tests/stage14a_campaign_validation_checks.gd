extends RefCounted

const Fixture = preload("res://tests/stage14a_campaign_fixture.gd")
const Combat = preload("res://tests/stage14a_combat_fixture.gd")
const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Progression = preload("res://run/chapter_progression_service.gd")
const Legacy = preload("res://meta/meta_service.gd")
const Result = preload("res://run/battle_result_data.gd")


func run(suite: Variant) -> void:
	await clue_ui(suite)
	await secret_failure(suite)
	for index: int in 150:
		var state := Data.make_state(index)
		for chapter: int in [1, 2]:
			Data.clear_data_fixture(state)
			suite.check(Progression.complete_chapter(state) and Progression.continue_chapter(state) and not Progression.continue_chapter(state), "Chapter switching pressure retains real service guards %d/%d" % [index, chapter])
	for index: int in 100:
		var state := Data.make_state(index)
		for chapter: int in [1, 2, 3]:
			Data.clear_data_fixture(state)
			Progression.complete_chapter(state)
			if chapter < 3: Progression.continue_chapter(state)
		for count: int in 6:
			state.campaign.clues.clear()
			for number: int in count: state.campaign.clues["FIXTURE_%d" % number] = {}
			suite.check(state.campaign.secret_eligible() == (count >= 3), "Secret condition pressure requires completed chapters and exact clue threshold %d/%d" % [index, count])
	await mechanism_pressure(suite)
	await cancellation(suite)
	await restart_pressure(suite)
	await complete_runs(suite)
	suite.observations14["validation"]["chapter_transitions"] = 300
	suite.observations14["validation"]["secret_condition_samples"] = 100


func clue_ui(suite: Variant) -> void:
	var helper := Fixture.new()
	var screen: Variant = await helper.fresh(suite, "clue-ui")
	await helper.visit(suite, screen, "C1_L0_N2")
	await helper.battle(suite, screen)
	await helper.visit(suite, screen, "C1_L1_N2")
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		suite.root.size = size
		await suite.frames13b()
		suite.check(screen.event_ui.choice_buttons.size() == 3, "Campaign clue is the third visible legal event action")
		for button: Button in screen.event_ui.choice_buttons:
			var rect := button.get_global_rect()
			suite.check(rect.position.x >= 0 and rect.end.x <= suite.root.get_visible_rect().size.x and rect.position.y >= 0 and rect.end.y <= suite.root.get_visible_rect().size.y, "Event choice is fully visible at physical size " + str(size))
		await suite.capture("14a-hidden-clue-event-%dx%d" % [size.x, size.y])
	await suite.click14(screen.event_ui.choice_buttons[-1])
	suite.check(screen.run_state.campaign.clues.size() == 1 and screen.run_state.event_history.back().choice_id == "CAMPAIGN_CLUE", "Real Godot clue button commits business history")
	await suite.click14(screen.event_ui.next_button)
	await suite.capture("14a-hidden-clue-count")
	suite.check(screen.run_state.campaign.clues.size() == 1 and not screen.run_state.record_campaign_clue(), "Leaving the event cannot grant a second clue")
	suite.check(screen.request_retreat() and screen.confirm_retreat(), "Clue UI sample exits through the original retreat business")


func secret_failure(suite: Variant) -> void:
	var helper := Fixture.new()
	var screen: Variant = await helper.fresh(suite, "secret-failure")
	var started := Time.get_ticks_msec()
	for chapter: int in [1, 2, 3]:
		await helper.chapter(suite, screen, true)
		if chapter < 3:
			suite.check(not screen.meta.stage_reward(screen.meta_run_token, screen.summary_data()), "Meta service refuses intermediate chapter settlement")
			await helper.continue_next(suite, screen)
	suite.check(screen.enter_secret_chapter(), "Secret failure sample enters actual optional chapter")
	await helper.chapter(suite, screen, false, false, false, true)
	await helper.visit(suite, screen, screen.run_state.route_graph.layers.back()[0])
	await helper.lose(suite, screen)
	suite.check(screen.run_state.run_outcome == "DEFEAT" and screen.run_state.campaign.completed_chapters == [1, 2, 3] and screen.run_state.campaign.campaign_completed and not screen.run_state.campaign.secret_chapter_completed, "Secret defeat remains failure while preserving three completed chapters")
	suite.check(screen.meta.reward(screen.meta_run_token).breakdown.victory == 0, "Secret failure cannot claim the final victory bonus")
	await suite.capture("14a-secret-defeated")
	suite.observations14["secret_failure"] = helper.finish_record(suite, screen, "I", started)


func mechanism_pressure(suite: Variant) -> void:
	var helper := Combat.new()
	var actions := 0
	for index: int in 100:
		var fixture := await helper.create(suite, 3, Data.Room.NodeType.BOSS_BATTLE)
		var engine: Variant = fixture.engine
		var actor: Variant = engine.boss_runtime.carrier()
		suite.check(await helper.place_player(suite, engine, actor, 2), "Pressure Boss has a legal target")
		await helper.act(suite, engine)
		while engine.boss_runtime.phase.current_phase == 1: await helper.hit(suite, engine, actor)
		for step: int in 10:
			var before: int = engine.boss_runtime.actions.size()
			await helper.act(suite, engine)
			suite.check(engine.boss_runtime.actions.size() == before + 1 and engine.boss_runtime.phase.current_phase == 2 and engine.boss_runtime.pending_mechanic.is_empty(), "Boss action stress consumes one turn and clears pending mechanism %d/%d" % [index, step])
			if step % 3 == 0: engine.presentation.skip_all()
			elif step % 3 == 1: engine.presentation.cancel_all()
			actions += 1
		suite.check(engine.player_units.size() == 2 and engine.boss_runtime.phase_history.size() == 2, "Repeated actions retain legal live targets and one phase transition")
		await helper.release(suite, fixture)
		fixture = await helper.create(suite, 1 + index % 4, Data.Room.NodeType.ELITE_BATTLE)
		await helper.release(suite, fixture)
	suite.observations14["validation"] = {"boss_actions": actions, "boss_created": 100, "boss_released": 100, "elite_created": 100, "elite_released": 100}


func core(engine: Variant) -> Dictionary:
	var players: Array = []
	for actor: Node2D in engine.player_units:
		players.append({"id": String(actor.name), "hp": actor.hp, "stress": actor.stress, "ap": actor.ap, "cooldowns": actor.skill_cooldowns.duplicate(true), "statuses": actor.statuses.summary()})
	return {"players": players, "boss_hp": engine.boss_runtime.carrier().hp, "phase": engine.boss_runtime.phase.current_phase,
		"phase_history": engine.boss_runtime.phase_history.duplicate(true), "actions": engine.boss_runtime.actions.duplicate(true), "effects": engine.boss_runtime.effect_history.duplicate(true)}


func cancellation(suite: Variant) -> void:
	var helper := Combat.new()
	for skip: bool in [false, true]:
		var fixture := await helper.create(suite, 1, Data.Room.NodeType.BOSS_BATTLE)
		var engine: Variant = fixture.engine
		var boss: Variant = engine.boss_runtime.carrier()
		await helper.hit(suite, engine, boss)
		var force := Combat.Force.new()
		force.suite = suite
		force.force_turn(engine, engine.player_units[0])
		engine.animation_settings.skip_animations = false
		engine.animation_settings.headless_realtime = true
		engine.select_skill(Combat.Skills.get_skill("heavy_blow"))
		suite.check(engine.play_selected_skill(boss.hex_coordinate) and engine.boss_runtime.phase.current_phase == 2 and engine.presentation_busy(), "Real phase transition has queued presentation before Skip/Cancel")
		var business := core(engine)
		if skip: engine.presentation.skip_all()
		else: engine.presentation.cancel_all()
		suite.check(core(engine) == business and not engine.presentation_busy() and engine.presentation.active_tween_count() == 0 and engine.unit_animator.active_proxy_count() == 0, "Phase Skip/Cancel preserves committed damage/AP and releases visual work")
		engine.initiative_queue.clear()
		engine.initiative_queue.append(Combat.Initiative.new(boss, engine.round_number))
		for actor: Node2D in engine.player_units + engine.enemy_units:
			if actor != boss: engine.initiative_queue.append(Combat.Initiative.new(actor, engine.round_number))
		engine.current_turn_index = 0
		engine.battle_state = engine.BattleState.TURN_TRANSITION
		engine.start_current_unit_turn()
		var plan: Variant = engine.current_enemy_action_snapshot
		engine._action_in_progress = true
		engine._execute_enemy_intent(boss, plan)
		engine._action_in_progress = false
		suite.check(engine.presentation_busy(), "Actual Boss damage queues feedback before cancellation")
		business = core(engine)
		if skip: engine.presentation.skip_all()
		else: engine.presentation.cancel_all()
		engine._execute_enemy_intent(boss, plan)
		suite.check(core(engine) == business and engine.boss_runtime.pending_mechanic.is_empty(), "Action Skip/Cancel and duplicate callback cannot apply a second hit")
		engine.end_current_unit_turn(engine.turn_serial, "controlled_cancel")
		await suite.frames13b()
		suite.check(engine._can_player_act() and not engine.presentation_busy(), "Original turn workflow restores player input after Skip/Cancel")
		await helper.release(suite, fixture)
	suite.observations14["validation"]["skip_cancel_cases"] = 4


func restart_pressure(suite: Variant) -> void:
	var helper := Fixture.new()
	var screen: Variant = await helper.fresh(suite, "restart-pressure")
	for index: int in 50:
		var state_ref: WeakRef = weakref(screen.run_state)
		await helper.visit(suite, screen, screen.run_state.route_graph.layers[0][0])
		var battle_ref: WeakRef = weakref(screen.battle)
		var old_id: int = screen.battle.get_instance_id()
		var generation: int = screen.generation
		suite.check(screen.request_abandon() and screen.confirm_abandon() and screen.restart_same_seed(), "Actual Campaign abandon and same-Seed restart %d" % index)
		await suite.frames13b()
		suite.check(state_ref.get_ref() == null and battle_ref.get_ref() == null, "Restart releases old Campaign/Run and Battle %d" % index)
		suite.check(screen.start_run(42, screen.setup_ui.get_members()), "Restart creates a fresh valid Campaign %d" % index)
		await helper.visit(suite, screen, screen.run_state.route_graph.layers[0][0])
		var snapshot: Dictionary = screen.run_state.export_data()
		screen._release_finished_battle(old_id, generation)
		var obsolete := Result.new()
		screen._on_battle_finished(obsolete, screen.battle, generation)
		suite.check(screen.run_state.export_data() == snapshot and screen.run_state.campaign.current_chapter == 1, "Old generation and source callbacks cannot affect restarted Campaign %d" % index)
		suite.check(screen.request_abandon() and screen.confirm_abandon() and screen.restart_same_seed(), "Stale-callback fixture exits without retaining a Battle")
		suite.check(screen.start_run(42, screen.setup_ui.get_members()), "Next restart iteration starts normally")
	suite.observations14["validation"]["campaign_restarts"] = 100
	screen.debug_tools_enabled = true
	await helper.visit(suite, screen, screen.run_state.route_graph.layers[0][0])
	suite.check(screen.battle.debug_clear_battle(), "Explicit debug-clear fixture uses original debug action")
	await suite.wait13b(func() -> bool: return screen.battle == null, "Debug clear still drains Battle before reward")
	suite.check(screen.run_state.debug_assisted and screen.summary_data().sample_kind == "DEBUG_ASSISTED", "Debug-assisted samples retain explicit markers")
	suite.check(screen.request_abandon() and screen.confirm_abandon(), "Debug sample ends through existing summary")
	var old_snapshot: Dictionary = suite.sample13b()
	var legacy_token := "stage13b01-compatibility-fixture"
	suite.check(screen.meta.stage_reward(legacy_token, old_snapshot) and screen.meta.claim(legacy_token), "Legacy reward format can still be staged and claimed")
	var legacy_record: Dictionary = screen.meta.reward(legacy_token)
	suite.check(screen.meta.open() and screen.meta.reward(legacy_token) == legacy_record and screen.meta.is_claimed(legacy_token), "Meta reload retains old claimed reward ledger alongside Campaign records")


func complete_runs(suite: Variant) -> void:
	var helper := Fixture.new()
	var records: Array[Dictionary] = []
	for index: int in 30:
		var screen: Variant = await helper.fresh(suite, "complete-pressure-%d" % index, 10000 + index)
		var started := Time.get_ticks_msec()
		for chapter: int in [1, 2, 3]:
			await helper.chapter(suite, screen, false)
			if chapter < 3: await helper.continue_next(suite, screen)
		suite.check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.campaign.completed_chapters == [1, 2, 3] and screen.run_state.completed_battles.size() == 9 and screen.run_state.campaign.visited_ids().size() == 18, "Complete controlled three-chapter pressure Run %d" % index)
		var record: Dictionary = helper.finish_record(suite, screen, "PRESSURE_%d" % index, started)
		record.erase("snapshot")
		records.append(record)
	suite.observations14["validation"]["controlled_standard_runs"] = 30
	suite.observations14["controlled_runs"] = records

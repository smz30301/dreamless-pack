extends RefCounted

const Fixture = preload("res://tests/stage14a_campaign_fixture.gd")
const Data = preload("res://tests/stage14a_campaign_data_checks.gd")
const Research = preload("res://meta/skill_research_service.gd")
const Store = preload("res://meta/meta_store.gd")
const Skills = preload("res://skills/skill_catalog.gd")


func run(suite: Variant) -> void:
	var helper := Fixture.new()
	var runs: Dictionary = suite.observations14.runs
	var screen: Variant = await helper.fresh(suite, "campaign-D")
	var start := Time.get_ticks_msec()
	await helper.chapter(suite, screen, false)
	suite.root.size = Vector2i(1152, 648)
	await suite.frames13b()
	suite.check(screen.chapter_ui.continue_button.get_global_rect().end.x <= 1152 and screen.chapter_ui.continue_button.get_global_rect().end.y <= 648, "Chapter continue button remains unobscured at 1152x648")
	await suite.capture("14a-chapter-clear-1152")
	await suite.click14(screen.chapter_ui.continue_button)
	suite.check(screen.run_state.campaign.current_chapter == 2 and screen.route_ui.visible, "Actual Godot continue button opens chapter two")
	for size: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		suite.root.size = size
		await suite.frames13b()
		await suite.wait13b(func() -> bool: return screen.route_ui.get_global_rect().size == suite.root.get_visible_rect().size, "Chapter map responds to the actual logical viewport at physical size " + str(size))
		suite.write_json_11bc("geometry-%dx%d-%s.json" % [size.x, size.y, suite.mode13b], {"window_size": str(suite.root.size), "content_scale_size": str(suite.root.content_scale_size), "viewport": str(suite.root.get_visible_rect()), "scene": str(screen.get_global_rect()), "map": str(screen.route_ui.get_global_rect())})
		suite.check(suite.root.size == size and screen.route_ui.get_global_rect().size == suite.root.get_visible_rect().size and screen.route_ui.node_buttons.size() == screen.run_state.route_graph.nodes.size(), "Chapter map fills scaled viewport and renders every variable-width candidate at physical size " + str(size))
		for id: String in screen.route_ui.node_buttons:
			var button: Button = screen.route_ui.node_buttons[id]
			suite.check(button.position.x >= 0 and button.position.x + button.size.x <= screen.route_ui.map_canvas.size.x + 1, "Map card stays within horizontal canvas bounds " + id)
		await suite.capture("14a-map-%dx%d" % [size.x, size.y])
	await suite.capture("14a-cross-chapter-resources")
	await suite.frames13b()
	await suite.click14(screen.squad_button)
	suite.check(screen.squad_overview.visible and screen.squad_overview.summary.text.contains("跨章共享牌库"), "Squad overview exposes current roster, resources and shared deck")
	await suite.capture("14a-cross-chapter-team")
	await suite.capture("14a-cross-chapter-shared-deck")
	await suite.click14(screen.squad_overview.get_ok_button())
	suite.check(not screen.squad_overview.visible and screen.route_ui.visible, "Actual return button restores the chapter map")
	await suite.frames13b()
	await suite.click14(screen.retreat_button)
	suite.check(screen.retreat_confirmation.visible, "Chapter two retreat asks existing final confirmation")
	await suite.click14(screen.retreat_confirmation.get_ok_button())
	suite.check(screen.run_state.run_outcome == "RETREATED" and screen.run_state.campaign.completed_chapters == [1], "Scenario D retreats in chapter two with chapter one records")
	await suite.capture("14a-chapter2-retreated")
	runs.D = helper.finish_record(suite, screen, "D", start)
	screen = await helper.fresh(suite, "campaign-E")
	start = Time.get_ticks_msec()
	for chapter: int in [1, 2]:
		await helper.chapter(suite, screen, false)
		await helper.continue_next(suite, screen)
	await helper.chapter(suite, screen, false, false, false, true)
	await helper.visit(suite, screen, screen.run_state.route_graph.layers.back()[0])
	await helper.lose(suite, screen)
	suite.check(screen.run_state.run_outcome == "DEFEAT" and screen.run_state.campaign.completed_chapters == [1, 2], "Scenario E has actual third-chapter Boss defeat without invented victory")
	await suite.capture("14a-chapter3-defeated")
	runs.E = helper.finish_record(suite, screen, "E", start)
	screen = await helper.fresh(suite, "campaign-F")
	start = Time.get_ticks_msec()
	for chapter: int in range(1, 4):
		await helper.chapter(suite, screen, false, true, true)
		suite.check(screen.run_state.living_members().size() == 4, "Four-member party remains intact after each chapter")
		if chapter < 3: await helper.continue_next(suite, screen)
	suite.check(screen.run_state.run_outcome == "VICTORY" and screen.run_state.recruitment_history.any(func(row: Dictionary) -> bool: return row.type == "REPLACE") and screen.run_state.campaign.elite_results.size() == 2, "Scenario F combines four members, recruitment, replacement, food/shop and real Elite/Boss battles")
	runs.F = helper.finish_record(suite, screen, "F", start)
	screen = await helper.fresh(suite, "campaign-G", 42, false)
	var research := Research.new(Store.new(screen.meta_save_path))
	suite.check(research.open(), "Custom researched Build uses original research service")
	var funded: Dictionary = research.store.state.export_data()
	funded.currency.research_points = 24
	suite.check(research.store.save_data(funded) and research.research("execute"), "Controlled funding followed by real atomic skill research")
	screen.builds.open()
	var preset: Dictionary = screen.builds.get_preset(screen.builds.selected_id())
	preset.starting_skill_loadouts[1] = ["execute", "mend", ""]
	suite.check(not screen.builds.save_preset(preset).is_empty(), "Researched skill saves in actual Build preset")
	screen._refresh_research_setup()
	screen._lab_return()
	var started: bool = screen.start_run(42, screen.setup_ui.get_members())
	suite.check(started, "Custom researched Build enters formal Campaign: " + screen.validation_error)
	if not started: return
	start = Time.get_ticks_msec()
	await helper.chapter(suite, screen, false)
	await helper.continue_next(suite, screen)
	suite.check(screen.run_state.party_members[1].active_skill_ids.has("execute") and screen.run_state.skill_pool_snapshot().has("execute"), "Researched equipped skill and permission snapshot survive chapter advance")
	await helper.visit(suite, screen, screen.run_state.route_graph.layers[0][0])
	suite.check(screen.battle.player_units[1].loadout.active_skill_ids.has("execute"), "Next chapter actual actor receives the researched Build")
	var engine: Variant = screen.battle
	var target: Node2D = engine.enemy_units[0]
	while target.hp * 2 > target.max_hp: await helper.combat.hit(suite, engine, target)
	var actor: Variant = engine.player_units[1]
	for coordinate: Vector2i in engine.grid.cells:
		if not engine.grid.is_blocked(coordinate) and not engine.grid.is_hazard(coordinate) and engine.grid.hex_distance(coordinate, target.hex_coordinate) == 1:
			engine._move_actor(actor, coordinate)
			break
	var force := Fixture.Combat.Force.new()
	force.suite = suite
	force.force_turn(engine, actor)
	var skill: Resource = Skills.get_skill("execute")
	var old_hp: int = target.hp
	var old_ap: int = actor.ap
	engine.select_skill(skill)
	suite.check(engine.play_selected_skill(target.hex_coordinate) and target.hp < old_hp and actor.ap == old_ap - skill.ap_cost, "Researched skill executes actual legal damage with original AP in the next chapter")
	await helper.battle(suite, screen)
	suite.check(screen.request_retreat() and screen.confirm_retreat(), "Custom Build sample ends safely after entering chapter two")
	runs.G = helper.finish_record(suite, screen, "G", start)
	var repeats: Array[Dictionary] = []
	for attempt: int in 2:
		screen = await helper.fresh(suite, "campaign-H-%d" % attempt, 4242)
		start = Time.get_ticks_msec()
		for chapter: int in range(1, 4):
			await helper.chapter(suite, screen, false)
			if chapter < 3: await helper.continue_next(suite, screen)
		var record: Dictionary = helper.finish_record(suite, screen, "H", start)
		var snapshot: Dictionary = record.snapshot
		repeats.append({"maps": snapshot.campaign_rooms, "members": snapshot.party_members, "deck": snapshot.run_deck_state, "supply": snapshot.supply_state,
			"encounters": snapshot.completed_battles.map(func(row: Dictionary) -> String: return row.encounter_id), "outcome": snapshot.run_outcome})
		runs.H = record
	suite.check(repeats[0] == repeats[1], "Scenario H same Seed reproduces all chapter maps, encounters and business outcomes")
	runs.H["same_seed_replays"] = 2
	suite.observations14["runs"] = runs
	suite.observations14["ui"] = {"sizes": [[1152, 648], [1280, 800]], "actual_continue_button": true, "actual_return_button": true, "actual_retreat_confirmation": true}

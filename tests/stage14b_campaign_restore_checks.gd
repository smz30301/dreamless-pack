extends "res://tests/stage14b_battle_restore_checks.gd"

const CampaignScene = preload("res://scenes/survival_campaign.tscn")
var screen: Node
var sandbox: String


func _run() -> void:
	root.size = Vector2i(1152, 648)
	sandbox = report_path.get_base_dir().path_join("isolated")
	check(DirAccess.make_dir_recursive_absolute(sandbox) == OK, "Isolated campaign fixture directory")
	screen = _fresh()
	await process_frame
	await _capture_ui("setup", [screen.setup_ui.start_button, screen.continue_button])
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Formal Build starts a saved campaign")
	await _settle()
	check(screen.save_checkpoint(), "Map checkpoint saves: " + screen.save_error)
	var before: Dictionary = Snapshot.capture_controller(screen)
	var meta_before: Dictionary = screen.meta.state_data()
	await _reopen()
	check(screen.continue_saved_run(), "Continue from fresh scene reads actual storage")
	await _settle()
	check(Snapshot.capture_controller(screen) == before, "Map continuation preserves all mutable business data")
	check(screen.meta.state_data() == meta_before, "Continuing active Run leaves permanent Meta untouched")
	check(screen.route_ui.visible and not screen.setup_ui.visible, "Map route is visible after continuation")
	await _capture_ui("map-restored", [screen.save_button, screen.abandon_button])
	var target: String = screen.run_state.route_graph.layers[0][0]
	check(screen.select_route_node(target), "Restored map enters a real battle")
	await _stable(screen.battle)
	await _settle()
	check(screen.save_checkpoint(), "Actual formal controller saves in-battle state: " + screen.save_error)
	before = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
	await _reopen()
	check(screen.continue_saved_run(), "Fresh scene restores the same active battle")
	await _settle()
	var after: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
	check(after == before, "Formal controller restore does not replay battle initialization")
	if after != before:
		for key: String in before:
			if before[key] != after[key]: print("CAMPAIGN_DIFFERENCE: ", key)
	check(screen.battle_frame.visible and screen.battle._run_initialized_ready, "Restored battle is mounted and interactive")
	await _capture_ui("battle-restored", [screen.save_button])
	screen.open_save_menu()
	await _capture_ui("save-menu", [screen.save_menu.get_ok_button(), screen.save_menu.get_cancel_button()])
	screen.save_menu.hide()
	check(screen.meta.state_data() == meta_before, "Battle continuation does not write Meta")
	var turn_before: int = screen.battle.turn_serial
	screen.battle._on_end_turn_pressed()
	await _stable(screen.battle)
	check(screen.battle.turn_serial > turn_before, "Restored battle advances a genuine turn")
	check(screen.save_checkpoint(), "Advanced battle can be saved again")
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Controller restore lifecycle leaves no orphan nodes")
	_finish()


func _fresh() -> Node:
	var result: Node = CampaignScene.instantiate()
	result.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	result.meta_save_path = sandbox.path_join("meta.json")
	result.run_save_path = sandbox.path_join("run")
	result.autosave_enabled = false
	result.animation_settings.skip_animations = true
	root.add_child(result)
	return result


func _reopen() -> void:
	screen.shutdown(); screen.free()
	await process_frame
	screen = _fresh()
	await process_frame


func _settle() -> void:
	for index: int in 5: await process_frame


func _capture_ui(label: String, buttons: Array) -> void:
	for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = dimensions
		await _settle()
		if is_instance_valid(screen.battle) and screen.battle_frame.visible:
			var engine: Node = screen.battle
			check(engine.get_node("DebugUI/Panel/Margin/Info/Legend").get_global_rect().end.y <= engine.get_viewport_rect().size.y, "Battle instructions remain fully inside viewport")
			check(engine.hand_ui.get_global_rect().end.x <= engine.panel.get_global_rect().position.x and engine.skill_ui.get_global_rect().end.x <= engine.panel.get_global_rect().position.x, "Battle sidebar does not overlap hand or skills at current resolution")
		for button: Button in buttons:
			var bounds := button.get_global_rect()
			var available: Vector2 = button.get_viewport().get_visible_rect().size
			check(button.is_visible_in_tree() and bounds.position.x >= 0 and bounds.position.y >= 0 and bounds.end.x <= available.x and bounds.end.y <= available.y, "Save UI control remains visible: %s / %s" % [label, dimensions])
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var captured: Image = root.get_texture().get_image()
			check(captured.save_png(report_path.get_base_dir().path_join("%s-%dx%d.png" % [label, dimensions.x, dimensions.y])) == OK, "Save actual rendered UI evidence")

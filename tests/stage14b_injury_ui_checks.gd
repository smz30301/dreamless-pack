extends "res://tests/stage14b_save_ui_checks.gd"

const Injuries = preload("res://run/run_injury_state.gd")


func _run() -> void:
	for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = dimensions
		for kind: int in [1, 6]:
			sandbox = report_path.get_base_dir().path_join("medical-%d-%d" % [kind, dimensions.x])
			DirAccess.make_dir_recursive_absolute(sandbox)
			screen = _fresh()
			check(screen.start_run(4242, screen.setup_ui.get_members()), "Start formal medical UI fixture")
			var state: RefCounted = screen.run_state
			var target: String = ""
			for id: String in state.route_graph.nodes:
				if state.route_graph.get_node(id).node_type == kind: target = id; break
			var helper := preload("res://tests/stage14b_transaction_restore_checks.gd").new()
			var path: Array[String] = []
			for id: String in state.route_graph.layers[0]:
				path = helper._path_to(state.route_graph, id, target)
				if not path.is_empty(): break
			helper.free()
			for id: String in path:
				check(state.select_route_node(id), "Controlled UI fixture follows real route topology")
				if id != target:
					state.route_graph.complete_current_node()
					state.run_phase = state.RunPhase.ROUTE_SELECTION
			var member: RefCounted = state.party_members[0]
			member.current_hp = 1
			Injuries.settle(member, path[0], 1)
			state.supply.grant("MEDICAL_UI", "CONTROLLED_FIXTURE", 0, 10)
			check(screen._open_selected_room({}), "Formal controller opens medical room")
			var view: Control = screen.node_ui if kind == 1 else screen.shop_ui
			await _click(view.member_buttons[member.run_member_id])
			view = screen.node_ui if kind == 1 else screen.shop_ui
			await _capture_medical(view, "medical-options-%d-%d" % [kind, dimensions.x])
			var care: Button
			for button: Button in view.choice_buttons:
				if button.get_meta("choice_id") == "INJURY_CARE": care = button; break
			await _click(care)
			await _settle()
			check(screen.save_checkpoint(), "Medical pending/result checkpoint saves")
			var before: Dictionary = Snapshot.capture_controller(screen)
			await _reopen()
			await _click(screen.continue_button)
			check(Snapshot.capture_controller(screen) == before, "Medical pending/result restores without charging or healing again")
			member = screen.run_state.party_members[0]
			if kind == 6:
				check(not Injuries.active(member).is_empty() and screen.run_state.supply.currency == 10, "Restored quote remains uncommitted")
				await _click(screen.shop_ui.confirm_button)
				check(screen.run_state.supply.currency == 7 and not screen.confirm_shop_purchase(), "Actual mouse confirmation charges once")
			else:
				check(not screen.choose_rest_option("INJURY_CARE"), "Restored camp result cannot treat twice")
			check(member.current_hp == 1 and Injuries.active(member).is_empty(), "Mouse treatment clears injury and retains HP")
			await _capture_medical(screen.node_ui if kind == 1 else screen.shop_ui, "medical-result-%d-%d" % [kind, dimensions.x])
			screen.shutdown(); screen.free(); screen = null
			await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Medical UI and restore cleanup leaves no orphan nodes")
	_finish()


func _capture_medical(view: Control, label: String) -> void:
	await _settle()
	var available: Vector2 = view.get_viewport().get_visible_rect().size
	var bounds: Rect2 = view.modal_panel.get_global_rect()
	check(bounds.position.x >= 0 and bounds.position.y >= 0 and bounds.end.x <= available.x and bounds.end.y <= available.y, "Medical panel fits viewport")
	for button: Button in view.choice_buttons:
		if not button.is_visible_in_tree(): continue
		bounds = button.get_global_rect()
		check(bounds.position.x >= 0 and bounds.end.x <= available.x, "Every medical option fits horizontal viewport")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(report_path.get_base_dir().path_join(label + ".png")) == OK, "Capture actual medical UI")

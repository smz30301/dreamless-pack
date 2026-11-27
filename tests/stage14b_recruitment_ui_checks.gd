extends "res://tests/stage14b_dynamic_recruitment_checks.gd"


func _run() -> void:
	for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = dimensions
		for full: bool in [false, true]:
			for kind: int in [4, 5, 6]:
				var label: String = "%d-%d-%s" % [dimensions.x, kind, "full" if full else "open"]
				await _open_room(kind, "-ui-" + label)
				if kind == 4:
					await _capture_source("rescue-objective-" + label, [])
					await _managed_battle(CampaignFixture.new())
				else:
					var view: Control = screen.event_ui if kind == 5 else screen.shop_ui
					await _capture_source("source-room-" + label, view.choice_buttons)
					var choice: String = "INVITE_COMPANION" if kind == 5 else "HIRE_COMPANION"
					await _click_source(_choice(view, choice))
				if screen.run_state.run_phase != screen.run_state.RunPhase.RECRUITMENT:
					check(false, "Actual source input opens recruitment phase"); _cleanup(); _finish(); return
				if full:
					for index: int in [3, 4]: screen.run_state.party_members.append(Fixture.State.Member.create_for_setup("RUN_DOG_%d" % index, "DOG_A", ["mark_prey", "rescue_step"]))
					screen._show_recruitment()
				await _settle()
				var source: Dictionary = Opportunities.current(screen.run_state)
				var plan: Dictionary = screen.recruitment_model.get_offer()
				var supply: Dictionary = screen.run_state.supply.export_data()
				await _capture_source("companion-offer-" + label, screen.recruitment_ui.choice_buttons)
				await _click_source(screen.recruitment_ui.choice_buttons[0])
				if full: await _click_source(screen.recruitment_ui.member_buttons[screen.run_state.party_members[0].run_member_id])
				await _capture_source("companion-confirm-" + label, [screen.recruitment_ui.confirm_button, screen.recruitment_ui.cancel_button])
				await _click_source(screen.recruitment_ui.cancel_button)
				check(screen.run_state.supply.export_data() == supply and screen.recruitment_model.get_offer() == plan, "Actual cancellation preserves original offer and all resources")
				await _click_source(screen.recruitment_ui.choice_buttons[0])
				if full: await _click_source(screen.recruitment_ui.member_buttons[screen.run_state.party_members[0].run_member_id])
				await _click_source(screen.recruitment_ui.confirm_button)
				check(source.completed and screen.run_state.living_members().size() == (4 if full else 3), "Actual confirmation joins or replaces through common model")
				check(screen.run_state.supply.food == supply.food - int(source.cost.food) and screen.run_state.supply.currency == supply.currency - int(source.cost.currency), "Mouse confirmation charges source cost once")
				await _capture_source("companion-result-" + label, [screen.recruitment_ui.next_button])
				await _click_source(screen.recruitment_ui.next_button)
				check(screen.run_state.run_phase == (screen.run_state.RunPhase.REST_NODE if kind == 6 else screen.run_state.RunPhase.ROUTE_SELECTION), "Actual result button returns to shop or map")
				_cleanup()
				await process_frame
	await _open_room(6, "-insufficient-ui")
	var state: RefCounted = screen.run_state
	state.supply.spend("INSUFFICIENT_UI", "CONTROLLED", 0, state.supply.currency)
	await _click_source(_choice(screen.shop_ui, "HIRE_COMPANION"))
	await _click_source(screen.recruitment_ui.choice_buttons[0])
	check(screen.recruitment_ui.confirm_button.disabled and screen.recruitment_ui._hint.text.contains("资源不足"), "Insufficient funds are explained and confirmation is disabled")
	await _capture_source("companion-insufficient", [screen.recruitment_ui.confirm_button, screen.recruitment_ui.cancel_button])
	await _click_source(screen.recruitment_ui.cancel_button)
	await _click_source(screen.recruitment_ui.skip_button)
	check(Opportunities.current(state).completed and state.supply.currency == 0 and state.party_members.size() == 2, "Insufficient offer can be declined without payment or membership change")
	_cleanup()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Source UI scenarios release every node")
	_finish()


func _cleanup() -> void:
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null


func _choice(view: Control, id: String) -> Button:
	for button: Button in view.choice_buttons:
		if button.get_meta("choice_id") == id: return button
	return null


func _click_source(button: Button) -> void:
	await _settle()
	if not is_instance_valid(button): check(false, "Source input button exists"); return
	check(button.is_visible_in_tree() and not button.disabled, "Source mouse target is visible and enabled")
	var window: Window = button.get_window()
	var receiver: Window = window
	var position := button.get_global_rect().get_center()
	if window != root and window.is_embedded(): position += Vector2(window.position); receiver = root
	var motion := InputEventMouseMotion.new()
	motion.position = position; motion.global_position = position
	receiver.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position; event.global_position = position; event.pressed = pressed
		receiver.push_input(event, true)
	await _settle()


func _capture_source(label: String, buttons: Array) -> void:
	await _settle()
	for button: Button in buttons:
		var bounds := button.get_global_rect()
		var available: Vector2 = button.get_viewport().get_visible_rect().size
		check(button.is_visible_in_tree() and bounds.position.x >= 0 and bounds.position.y >= 0 and bounds.end.x <= available.x and bounds.end.y <= available.y, "Source controls remain entirely inside viewport: " + label)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(report_path.get_base_dir().path_join(label + ".png")) == OK, "Capture actual recruitment source UI")

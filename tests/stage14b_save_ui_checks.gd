extends "res://tests/stage14b_campaign_restore_checks.gd"


func _run() -> void:
	for dimensions: Vector2i in [Vector2i(1152, 648), Vector2i(1280, 800)]:
		root.size = dimensions
		sandbox = report_path.get_base_dir().path_join("ui-%dx%d" % [dimensions.x, dimensions.y])
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		await _save_ui_evidence("setup-continue")
		await _click(screen.setup_ui.start_button)
		check(not screen.setup_ui.visible and screen.run_state != null, "Mouse starts formal Campaign")
		await _click(screen.save_button)
		check(screen.save_menu.visible, "Mouse opens save menu")
		await _save_ui_evidence("active-save-menu")
		await _click(screen.save_menu.get_ok_button())
		check(screen.run_store.inspect().get("status") == "ACTIVE", "Mouse saves actual active checkpoint")
		var token: String = screen.meta_run_token
		await _reopen()
		await _click(screen.setup_ui.start_button)
		check(screen.overwrite_dialog.visible, "Existing checkpoint opens overwrite confirmation")
		await _click(screen.overwrite_dialog.get_cancel_button())
		check(screen.setup_ui.visible and screen.run_store.inspect().campaign_id == token, "Cancel overwrite retains original Campaign")
		await _click(screen.continue_button)
		check(not screen.setup_ui.visible and screen.meta_run_token == token and screen.route_ui.visible, "Mouse continues original Campaign and displays map")
		await _save_ui_evidence("continue-success")
		await _click(screen.save_button)
		await _click(screen.save_menu.get_cancel_button())
		check(not screen.save_menu.visible and not screen._exit_pending, "Cancel save menu returns to adventure")
		await _reopen()
		var record: Dictionary = screen.run_store.inspect()
		var damaged_path: String = screen.run_store.directory.path_join("%020d.json" % (int(record.sequence) + 1))
		var damaged := FileAccess.open(damaged_path, FileAccess.WRITE)
		damaged.store_string("{broken-test-checkpoint"); damaged.close()
		screen.refresh_continue()
		await _click(screen.continue_button)
		check(screen.recover_dialog.visible and screen.setup_ui.visible, "Damaged latest file requires recovery confirmation")
		await _save_ui_evidence("damaged-save-recovery")
		await _click(screen.recover_dialog.get_cancel_button())
		check(screen.setup_ui.visible and FileAccess.file_exists(damaged_path), "Cancel recovery preserves corruption evidence")
		await _click(screen.continue_button)
		await _click(screen.recover_dialog.get_ok_button())
		check(screen.route_ui.visible and screen.meta_run_token == token and FileAccess.file_exists(damaged_path), "Confirmed recovery resumes previous Campaign without deleting damaged file")
		await _reopen()
		var delete_button: Button = _button_with_text("删除活动存档")
		await _click(delete_button)
		check(screen.delete_dialog.visible, "Delete opens explicit confirmation")
		await _click(screen.delete_dialog.get_cancel_button())
		check(screen.run_store.inspect().get("status") == "ACTIVE", "Cancel deletion preserves active checkpoint")
		await _click(screen.setup_ui.start_button)
		await _click(screen.overwrite_dialog.get_ok_button())
		check(screen.meta_run_token != token and not screen.setup_ui.visible, "Confirmed overwrite starts a distinct Campaign")
		await _click(screen.save_button)
		await _click(screen.save_menu.get_ok_button())
		check(screen.run_store.inspect().campaign_id == screen.meta_run_token, "Confirmed replacement commits new Campaign identity")
		await _reopen()
		await _click(_button_with_text("删除活动存档"))
		await _click(screen.delete_dialog.get_ok_button())
		check(screen.run_store.inspect().get("status") == "DELETED" and screen.continue_button.disabled, "Confirmed deletion removes continue entry")
		screen.shutdown(); screen.free(); screen = null
		await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Mouse save workflows leave no orphan nodes")
	_finish()


func _save_ui_evidence(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await _settle()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(report_path.get_base_dir().path_join("%s-%dx%d.png" % [label, root.size.x, root.size.y])) == OK, "Capture real save UI workflow")


func _button_with_text(text: String) -> Button:
	for candidate: Node in screen.find_children("*", "Button", true, false):
		if candidate.text == text: return candidate
	return null


func _click(button: Button) -> void:
	await _settle()
	if DisplayServer.get_name() != "headless": await RenderingServer.frame_post_draw
	if not is_instance_valid(button): check(false, "Mouse target button exists"); return
	check(button.is_visible_in_tree() and not button.disabled, "Mouse target is visible and enabled")
	var window: Window = button.get_window()
	var position := button.get_global_rect().get_center()
	var receiver := window
	if window != root and window.is_embedded():
		position += Vector2(window.position)
		receiver = root
	var motion := InputEventMouseMotion.new()
	motion.position = position; motion.global_position = position
	receiver.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position; event.global_position = position
		event.pressed = pressed
		receiver.push_input(event, true)
	await _settle()

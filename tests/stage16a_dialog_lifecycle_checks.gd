extends "res://tests/stage14b_campaign_restore_checks.gd"

var samples: int = 10
var part: String = "dialog"
var skip_presentation: bool = false
var observations: Dictionary = {"scope": "REAL_CAMPAIGN_RESTORE_DIALOG_AND_SCENE_LIFECYCLE", "dialog_states": [], "restores": [], "lifecycle": [], "screenshots": [], "engine_diagnostic_status": "EXTERNAL_RUNNER_STDERR_SCAN_REQUIRED"}
const DIALOG_FIELDS: Array[String] = ["save_menu", "overwrite_dialog", "delete_dialog", "recover_dialog", "abandon_confirmation", "retreat_confirmation"]


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--samples="): samples = maxi(1, int(argument.trim_prefix("--samples=")))
		if argument.begins_with("--part="): part = argument.trim_prefix("--part=")
		if argument == "--animation=skip": skip_presentation = true
		if argument.begins_with("--report-dir=") and report_path.is_empty(): report_path = argument.trim_prefix("--report-dir=").path_join("checks.json")
	if report_path.is_empty(): print("Explicit --report or --report-dir is required"); quit(2); return
	DirAccess.make_dir_recursive_absolute(report_path.get_base_dir())
	root.size = Vector2i(1152, 648)
	if part == "lifecycle": await _scene_pressure()
	else: await _restore_dialog_pressure()
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await _settle()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Final pressure fixture leaves no orphan nodes")
	var result: Dictionary = {"passed": failures.is_empty(), "checks": checks, "failures": failures, "part": part, "samples": samples, "observations": observations}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t", false)); file.close()
	else: check(false, "Cannot write Stage16A dialog/lifecycle report")
	print(JSON.stringify({"passed": failures.is_empty(), "checks": checks, "failures": failures}))
	quit(0 if failures.is_empty() else 1)


func _fresh() -> Node:
	var result: Node = CampaignScene.instantiate()
	result.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	result.meta_save_path = sandbox.path_join("meta.json")
	result.run_save_path = sandbox.path_join("run")
	result.autosave_enabled = false
	result.animation_settings.skip_animations = skip_presentation
	result.animation_settings.headless_realtime = true
	root.add_child(result)
	return result


func _restore_dialog_pressure() -> void:
	for sample: int in samples:
		sandbox = report_path.get_base_dir().path_join("isolated-dialog-%03d" % sample)
		DirAccess.make_dir_recursive_absolute(sandbox)
		screen = _fresh()
		await _settle()
		check(screen.start_run(4242, screen.setup_ui.get_members()), "Dialog sample starts a real campaign")
		await _wait_ready()
		check(screen.request_retreat(), "Legal map retreat opens its real confirmation")
		_record_dialogs(sample, "map-retreat-open")
		await _cancel(screen.retreat_confirmation)
		check(not screen._retreat_pending and not screen.retreat_confirmation.visible, "Actual retreat cancel input clears the business pending flag")
		var selected: bool = screen.select_route_node(screen.run_state.route_graph.layers[0][0])
		check(selected, "Dialog sample enters actual Battle: %s / %s / %s" % [screen.validation_error, screen.save_error, screen.checkpoint_error()])
		observations["selection"] = {"accepted": selected, "save_error": screen.save_error, "validation_error": screen.validation_error, "phase": screen.run_state.run_phase, "individual_sync_pending": screen._individual_sync_pending, "route_tweens": screen.route_ui.active_tween_count()}
		if not is_instance_valid(screen.battle):
			screen.shutdown(); screen.free(); screen = null
			await _settle()
			continue
		await _stable(screen.battle)
		await _wait_ready()
		check(screen.save_checkpoint(), "Actual Battle is saved before scene destruction")
		var expected: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
		await _reopen()
		check(screen.continue_saved_run(), "A fresh scene restores the on-disk actual Battle")
		await _settle()
		if not is_instance_valid(screen.battle):
			check(false, "Restored scene must contain the actual Battle before continuing")
			screen.shutdown(); screen.free(); screen = null
			await _settle()
			continue
		check(Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle)) == expected, "Restored Battle preserves exact business snapshot before the genuine turn")
		var turn: int = screen.battle.turn_serial
		screen.battle._on_end_turn_pressed()
		await _stable(screen.battle)
		await _wait_ready()
		check(screen.battle.turn_serial > turn, "Restored Battle advances a genuine player/enemy turn")
		observations.restores.append({"sample": sample, "turn_before": turn, "turn_after": screen.battle.turn_serial, "source_scenario": "stage14b_process_restart_checks.gd:43", "kind": "SAME_PROCESS_FRESH_SCENE_AND_REAL_DISK_RESTORE"})
		for repeat: int in 10:
			_record_dialogs(sample, "before-save-%02d" % repeat)
			screen.open_save_menu()
			await _settle()
			_record_dialogs(sample, "save-open-%02d" % repeat)
			check(screen.save_menu.visible, "Actual save dialog opens after Battle resume")
			if sample == 0 and repeat == 0: await _shot("save-after-battle-resume")
			await _cancel(screen.save_menu)
			check(not screen.save_menu.visible, "Actual save dialog cancel button hides its owning instance")
			check(screen.request_abandon(), "Actual legal abandon request opens confirmation after save closes")
			await _settle()
			_record_dialogs(sample, "abandon-open-%02d" % repeat)
			await _cancel(screen.abandon_confirmation)
			check(not screen._abandon_pending and not screen.abandon_confirmation.visible, "Actual abandon cancel input clears pending state")
			_record_dialogs(sample, "after-cancel-%02d" % repeat)
		check(screen.request_abandon(), "Original restart reproducer requests abandon after a genuine restored turn")
		_record_dialogs(sample, "original-line43-before-confirm")
		check(screen.confirm_abandon(), "Original restart reproducer directly confirms abandon while the real dialog is visible")
		await _settle()
		_record_dialogs(sample, "original-line43-after-confirm")
		check(not screen._summary_pending and screen.run_store.inspect().get("status") == "CLOSED", "Original restored Battle finish chain persists and closes once")
		if sample == 0: await _shot("summary-original-direct-confirm")
		screen.shutdown(); screen.free(); screen = null
		await _settle()
		check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Every restored dialog sample releases all scene nodes")


func _scene_pressure() -> void:
	var cycles: int = 1 if samples == 1 else maxi(100, samples)
	for cycle: int in cycles:
		sandbox = report_path.get_base_dir().path_join("isolated-lifecycle-%03d" % cycle)
		DirAccess.make_dir_recursive_absolute(sandbox)
		var begin: int = Time.get_ticks_usec()
		var memory_before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
		screen = _fresh()
		await _settle()
		var settings: RefCounted = screen.animation_settings
		var weak: WeakRef = weakref(screen)
		var settings_connections_before: int = settings.changed.get_connections().size()
		screen.open_kennel()
		await process_frame
		screen.kennel_ui.close()
		screen.open_build_editor()
		await process_frame
		screen.build_editor.close()
		check(screen.start_run(4242, screen.setup_ui.get_members()), "Lifecycle cycle enters actual route after Kennel and Build")
		await _settle()
		if cycle % 10 == 0:
			check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Lifecycle sampled cycle mounts actual Battle")
			await _stable(screen.battle)
			await _wait_ready()
			check(screen.save_checkpoint(), "Lifecycle sampled Battle can checkpoint")
		var route: Control = screen.route_ui
		var battle_weak: WeakRef = weakref(screen.battle) if is_instance_valid(screen.battle) else null
		screen.shutdown()
		check(route.active_tween_count() == 0 and route.active_proxy_count() == 0, "Shutdown releases all actual route tweens and proxies before scene free")
		var settings_connections_shutdown: int = settings.changed.get_connections().size()
		screen.free(); screen = null
		await _settle()
		var settings_connections_after: int = settings.changed.get_connections().size()
		var orphans: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		check(weak.get_ref() == null and (battle_weak == null or battle_weak.get_ref() == null), "Actual Campaign and sampled Battle instances are freed")
		check(settings_connections_after == 0, "External retained settings object has no callbacks to destroyed scenes")
		check(orphans == 0, "Lifecycle cycle orphan nodes remain zero")
		observations.lifecycle.append({"cycle": cycle, "elapsed_usec": Time.get_ticks_usec() - begin, "static_memory_before": memory_before, "static_memory_after": int(Performance.get_monitor(Performance.MEMORY_STATIC)), "node_count_after": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)), "object_count_after": int(Performance.get_monitor(Performance.OBJECT_COUNT)), "resource_count_after": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)), "orphan_nodes": orphans, "settings_connections_before": settings_connections_before, "settings_connections_shutdown": settings_connections_shutdown, "settings_connections_after": settings_connections_after, "global_processed_tweens_after": get_processed_tweens().size()})
		check(get_processed_tweens().is_empty(), "No active SceneTree tweens remain after isolated scene free")
		settings = null
	observations["cycles"] = cycles
	observations["smoke_only"] = cycles < 100
	observations["memory_scope"] = "GODOT_STATIC_MONITOR_AND_RETAINED_RESOURCE_COUNTS; NOT_OS_RSS_OR_ABSOLUTE_LEAK_PROOF"


func _record_dialogs(sample: int, phase: String) -> void:
	var states: Array = []
	var visible_count: int = 0
	for field: String in DIALOG_FIELDS:
		var dialog: ConfirmationDialog = screen.get(field)
		if dialog.visible: visible_count += 1
		states.append({"variable": field, "instance_id": dialog.get_instance_id(), "node_path": String(dialog.get_path()), "title": dialog.title, "visible": dialog.visible, "transient": dialog.transient, "exclusive": dialog.exclusive, "position": [dialog.position.x, dialog.position.y], "size": [dialog.size.x, dialog.size.y], "embedded": dialog.is_embedded(), "confirmed_connections": dialog.confirmed.get_connections().size(), "canceled_connections": dialog.canceled.get_connections().size()})
	observations.dialog_states.append({"sample": sample, "phase": phase, "visible_count": visible_count, "abandon_pending": screen._abandon_pending, "retreat_pending": screen._retreat_pending, "dialogs": states})
	check(visible_count <= 1, "Legal dialog sequence never shows multiple modal confirmations: " + phase)


func _wait_ready() -> void:
	for frame: int in 1000:
		await process_frame
		if screen.route_ui.active_tween_count() == 0 and (not is_instance_valid(screen.battle) or BattleSnapshot.safe_error(screen.battle).is_empty()): return
	check(false, "Actual route and Battle presentation must settle before the next measured operation")


func _cancel(dialog: ConfirmationDialog) -> void:
	await _settle()
	var button: Button = dialog.get_cancel_button()
	var point: Vector2 = Vector2(dialog.position) + button.get_global_rect().get_center()
	var trace: Dictionary = {"dialog": dialog.title, "position": [dialog.position.x, dialog.position.y], "cancel_global_rect": str(button.get_global_rect()), "point": [point.x, point.y], "confirmed": 0, "canceled": 0, "run_before": screen.run_state.run_outcome}
	var on_confirmed: Callable = func() -> void: trace.confirmed += 1
	var on_canceled: Callable = func() -> void: trace.canceled += 1
	dialog.confirmed.connect(on_confirmed)
	dialog.canceled.connect(on_canceled)
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	await process_frame
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		root.push_input(event, true)
		await process_frame
	await _settle()
	await _wait_ready()
	trace["run_after"] = screen.run_state.run_outcome
	trace["visible_after"] = dialog.visible
	observations["cancel_input"] = observations.get("cancel_input", [])
	observations.cancel_input.append(trace)
	dialog.confirmed.disconnect(on_confirmed)
	dialog.canceled.disconnect(on_canceled)


func _shot(label: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	var path: String = report_path.get_base_dir().path_join(label + ".png")
	check(image.save_png(path) == OK, "Save actual rendered popup evidence")
	observations.screenshots.append({"path": path, "pixels": [image.get_width(), image.get_height()]})

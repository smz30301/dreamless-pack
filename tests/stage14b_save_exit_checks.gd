extends "res://tests/stage14b_save_ui_checks.gd"

var exit_case: String = ""
var expected_campaign: String = ""
var expected_turn: int = 0


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
		if argument.begins_with("--exit-case="): exit_case = argument.trim_prefix("--exit-case=")
	if sandbox.is_empty() or exit_case not in ["menu", "close"]:
		check(false, "Explicit isolated exit fixture required"); _finish(); return
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	screen.autosave_enabled = true
	check(screen.start_run(4242, screen.setup_ui.get_members()), "Create Campaign for actual process exit")
	expected_campaign = screen.meta_run_token
	await create_timer(0.8).timeout
	check(screen.run_store.inspect().get("status") == "ACTIVE", "Automatic timer creates checkpoint without manual save")
	var sequence: int = screen.run_store.inspect().sequence
	await create_timer(0.8).timeout
	check(screen.run_store.inspect().sequence == sequence, "Idle automatic timer does not duplicate immutable versions")
	root.tree_exiting.connect(_record_exit)
	if exit_case == "menu":
		await _click(screen.save_button)
		await _click(_button_with_text("保存并退出"))
	else:
		check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Enter real battle before close notification")
		await _stable(screen.battle)
		expected_turn = screen.battle.turn_serial
		screen.battle._on_end_turn_pressed()
		screen._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)


func _record_exit() -> void:
	var record: Dictionary = screen.run_store.inspect()
	check(record.get("status") == "ACTIVE" and record.get("campaign_id") == expected_campaign, "Actual process exit retains original active Campaign")
	if exit_case == "close":
		check(not record.get("snapshot", {}).get("battle", {}).is_empty(), "Close notification waits for stable Battle checkpoint")
		if not record.get("snapshot", {}).get("battle", {}).is_empty():
			check(record.snapshot.battle.state.turn_serial > expected_turn, "Queued exit saves after genuine next turn rather than incomplete action")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"scope": "REAL_PROCESS_EXIT_WITH_CONTROLLED_INPUT", "exit_case": exit_case}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file != null: file.store_string(JSON.stringify(result, "\t")); file.close()
	print(JSON.stringify(result))

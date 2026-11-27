extends "res://tests/stage14b_campaign_restore_checks.gd"


func _run() -> void:
	var action := ""
	var battle_case := false
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
		if argument.begins_with("--action="): action = argument.trim_prefix("--action=")
		if argument == "--battle": battle_case = true
	if sandbox.is_empty() or action not in ["create", "resume"]: check(false, "Explicit isolated restart arguments required"); _finish(); return
	DirAccess.make_dir_recursive_absolute(sandbox)
	screen = _fresh()
	if action == "create":
		check(screen.start_run(4242, screen.setup_ui.get_members()), "Independent process creates Campaign")
		if battle_case:
			check(screen.select_route_node(screen.run_state.route_graph.layers[0][0]), "Independent process enters Battle")
			await _stable(screen.battle)
		await _settle()
		check(screen.save_checkpoint(), "Independent process commits checkpoint")
	else:
		var record: Dictionary = screen.run_store.inspect()
		if OS.get_cmdline_user_args().has("--expect-rejected"):
			check(record.is_empty() and not screen.run_store.error_message.is_empty(), "Incomplete development snapshot is rejected explicitly")
			screen.shutdown(); screen.free(); screen = null
			_finish(); return
		if record.get("status") != "ACTIVE":
			check(false, "Restart fixture lacks valid active checkpoint: " + screen.run_store.error_message)
			screen.shutdown(); screen.free(); screen = null
			_finish(); return
		var saved: Dictionary = record.snapshot
		var permanent: Dictionary = screen.meta.state_data()
		check(screen.continue_saved_run(), "New Godot process resumes previous process storage")
		await _settle()
		var live: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
		check(live == saved, "Independent process restores exact saved business state")
		check(screen.meta.state_data() == permanent, "Independent process resume preserves Meta")
		if battle_case:
			var turn: int = screen.battle.turn_serial
			screen.battle._on_end_turn_pressed()
			await _stable(screen.battle)
			check(screen.battle.turn_serial > turn, "Independent process resumes actual Battle turn")
			check(screen.request_abandon() and screen.confirm_abandon(), "Independent battle restart completes resumed Run through original abandon")
		else:
			check(screen.request_retreat() and screen.confirm_retreat(), "Independent process finishes resumed Campaign through retreat")
			check(screen.run_store.inspect().status == "CLOSED" and not screen.meta.reward(screen.meta_run_token).is_empty(), "Resumed Campaign finalization persists once")
		check(not screen._summary_pending and screen.run_store.inspect().status == "CLOSED", "Every restart cycle completes Run and both permanent archives")
		var token: String = screen.meta_run_token
		check(screen.claim_meta_reward(token) and not screen.claim_meta_reward(token), "Each restarted Campaign reward is claimed exactly once")
		permanent = screen.meta.state_data()
		screen._show_summary()
		check(screen.meta.state_data() == permanent and screen.restart_same_seed() and screen.setup_ui.visible, "Complete restart cycle returns to playable setup without repeat archive")
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Independent process lifecycle clean")
	_finish()

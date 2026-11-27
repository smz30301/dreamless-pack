extends "res://tests/stage14b_campaign_restore_checks.gd"


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
	if sandbox.is_empty(): check(false, "Explicit isolated migration fixture required"); _finish(); return
	screen = _fresh()
	var record: Dictionary = screen.run_store.inspect()
	check(record.get("status") == "ACTIVE", "Existing old committed file migrates to active record")
	if record.get("status") != "ACTIVE": screen.shutdown(); screen.free(); screen = null; _finish(); return
	check(record.snapshot.run_save_version == Snapshot.RUN_SAVE_VERSION and record.snapshot.run.state.survival_rules_version < 2, "Migration retains previous gameplay rule version")
	check(screen.continue_saved_run(), "Formal controller restores migrated disk file")
	await _settle()
	var live: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	check(live == record.snapshot, "Migrated old file restores complete exact business state")
	if not screen.shop_model.pending.is_empty():
		check(screen.shop_model.pending.product_id == "INJURY_CARE" and screen.run_state.supply.currency == 10, "Old pending medical service remains unpaid")
		check(screen.confirm_shop_purchase() and not screen.confirm_shop_purchase(), "Migrated medical quote confirms once")
		check(screen.run_state.supply.currency == 7, "Migrated service charges original price once")
	else:
		var turn: int = screen.battle.turn_serial
		screen.battle._on_end_turn_pressed()
		await _stable(screen.battle)
		check(screen.battle.turn_serial > turn, "Migrated old battle advances actual turn")
	await _settle()
	check(screen.save_checkpoint() and screen.run_store.inspect().snapshot.run_save_version == Snapshot.RUN_SAVE_VERSION, "Subsequent transaction persists latest schema")
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Old file migration leaves no orphan nodes")
	_finish()

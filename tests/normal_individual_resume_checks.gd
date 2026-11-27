extends "res://tests/stage14b_campaign_restore_checks.gd"


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
	if sandbox.is_empty(): check(false, "Explicit isolated process fixture required"); _finish(); return
	screen = _fresh()
	var record: Dictionary = screen.run_store.inspect()
	check(record.get("status") == "ACTIVE", "Independent process finds archived active Campaign: " + screen.run_store.error_message)
	if record.get("status") != "ACTIVE": screen.shutdown(); screen.free(); screen = null; _finish(); return
	var saved: Dictionary = record.snapshot
	var permanent: Dictionary = screen.meta.state_data()
	check(screen.continue_saved_run(), "Independent process formally continues saved individual Campaign")
	await _settle()
	if screen.run_state == null: screen.shutdown(); screen.free(); screen = null; _finish(); return
	var live: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle) if is_instance_valid(screen.battle) else {})
	check(live == saved, "Independent process restores exact individual, reveal, candidate, Battle/Boss and RNG state")
	check(screen.meta.state_data() == permanent, "Ordinary independent restore cannot duplicate any permanent transaction")
	check(screen.run_state.uses_individuals() and screen.meta.state_data().meta_version == 2, "Independent restore keeps formal Meta2 individual mode")
	for member: RefCounted in screen.run_state.party_members:
		check(member.persistent_dog_id == member.persistent_dog_snapshot.persistent_dog_id and member.stats_snapshot == member.persistent_dog_snapshot.base_stats, "Independent restore retains fixed member identity and stats")
	if is_instance_valid(screen.battle):
		var turn: int = screen.battle.turn_serial
		screen.battle.enemy_turn_delay = 0.001
		screen.battle._on_end_turn_pressed()
		await _stable(screen.battle)
		check(is_instance_valid(screen.battle) and screen.battle.turn_serial > turn, "Restored real Battle advances an actual turn")
	check(screen.save_checkpoint(), "Continued independent state writes a new valid checkpoint: " + screen.save_error)
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Independent individual Campaign process releases all nodes")
	_finish()

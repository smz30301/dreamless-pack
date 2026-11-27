extends "res://tests/stage14b_dynamic_recruitment_checks.gd"


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fixture="): sandbox = argument.trim_prefix("--fixture=")
	if sandbox.is_empty(): check(false, "Explicit isolated legacy source fixture required"); _finish(); return
	screen = _fresh()
	var record: Dictionary = screen.run_store.inspect()
	check(record.get("status") == "ACTIVE", "Previously committed source checkpoint remains readable")
	if record.get("status") != "ACTIVE": screen.shutdown(); screen.free(); screen = null; _finish(); return
	var permanent: Dictionary = screen.meta.state_data()
	check(screen.continue_saved_run(), "Formal controller restores original source domain without reroll")
	await _settle()
	check(Snapshot.capture_controller(screen) == record.snapshot and screen.meta.state_data() == permanent, "Old source cache and archived ownership restore exactly")
	var source: Dictionary = Opportunities.current(screen.run_state)
	check(source.completed and source.source_type == "SHOP", "Known historical fixture retains paid shop result")
	var old_seed: int = preload("res://run/run_seed.gd").campaign_domain_seed("RECRUIT_OPPORTUNITY", screen.run_state.run_seed, source.chapter_id, source.source_id)
	check(source.candidate_seed == old_seed and screen.recruitment_model.get_offer().seed == old_seed, "Known original Campaign-token seed is retained only as saved compatibility data")
	check(not screen.confirm_recruitment() and screen.finish_utility_node() and screen.finish_utility_node(), "Historical paid source cannot duplicate and returns normally to route")
	check(screen.save_checkpoint() and screen.request_abandon() and screen.confirm_abandon() and not screen._summary_pending, "Old source data can continue and finalize through current storage")
	screen.shutdown(); screen.free(); screen = null
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Historical source restore releases all nodes")
	_finish()

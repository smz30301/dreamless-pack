extends "res://tests/stage16a_performance_checks.gd"


func _run() -> void:
	part = "query"
	check(not report_path.is_empty() and sample_count == 10 and dog_count in [4, 500], "Query microbench requires an isolated report, ten samples and four or five hundred dogs")
	check(requested_resolution in [Vector2i(1152, 648), Vector2i(1280, 800)], "Query microbench uses an existing acceptance resolution")
	if not failures.is_empty(): _write_result(); quit(1); return
	root.size = requested_resolution
	sampler = Probe.FrameSampler.new()
	root.add_child(sampler)
	sampler.watch_viewport(root, "root")
	await _idle_frames(8)
	await _profile("readonly-query")
	_expand_roster()
	screen.open_kennel()
	await _idle_frames(8)
	check(screen.kennel_ui.character_list.item_count == dog_count + 16, "Real opened kennel contains every permanent dog and all existing breed rows")
	var before: Dictionary = screen.meta.state_data()
	var disk_before: String = FileAccess.get_sha256(screen.meta_save_path)
	var expected_ids: Array[String] = screen.ownership.eligible_individual_ids()
	fixture_details["query_scope"] = "Existing public queries and actual kennel selection; initialization, invariant snapshots and report writes are outside query sync timing"
	fixture_details["query_disk_sha256_before"] = disk_before
	fixture_details["query_preparation_kennel_opens"] = 1
	check(not disk_before.is_empty() and expected_ids.size() >= 2, "Strictly saved query fixture has a hash and deployable permanent identities")
	for sample: int in sample_count:
		var actions: Array[Dictionary] = [
			{"name": "query_build_validate", "action": func() -> bool: return screen.builds.validate(screen.builds.selected_id()).is_empty()},
			{"name": "query_kennel_select_character", "action": func() -> bool:
				screen.kennel_ui._select_character(sample % dog_count)
				return screen.kennel_ui.selected_id == str(screen.kennel_ui.character_list.get_item_metadata(sample % dog_count))},
			{"name": "query_get_individuals", "action": func() -> bool: return screen.ownership.get_individuals().size() == dog_count},
			{"name": "query_eligible_individual_ids", "action": func() -> bool: return screen.ownership.eligible_individual_ids() == expected_ids}]
		for action: Dictionary in actions:
			await _measure(action.name, sample, "PURE_QUERY_REAL_KENNEL", action.action)
			var state_same: bool = screen.meta.state_data() == before
			var disk_after: String = FileAccess.get_sha256(screen.meta_save_path)
			observations.back()["query_state_unchanged"] = state_same
			observations.back()["query_disk_sha256_after"] = disk_after
			observations.back()["query_disk_unchanged"] = disk_after == disk_before
			check(state_same and disk_after == disk_before, "Pure query leaves exact Meta state and committed bytes unchanged: " + str(action.name))
			await _idle_frames(2)
	fixture_details["query_state_unchanged_after_all_samples"] = screen.meta.state_data() == before
	fixture_details["query_disk_sha256_after_all_samples"] = FileAccess.get_sha256(screen.meta_save_path)
	await _release_scene()
	await _idle_frames(8)
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Query microbench releases all owned scenes without orphan nodes")
	sampler.active = false
	_write_result()
	sampler.free()
	quit(0 if failures.is_empty() else 1)

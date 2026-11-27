extends "res://tests/stage14b_save_contract_checks.gd"

const Store = preload("res://run/run_save_service.gd")


func _run() -> void:
	if report_path.is_empty(): quit(1); return
	var store := Store.new(report_path.get_base_dir().path_join("isolated-slot"))
	var snapshot := make_snapshot(Fixture.make_state(4242))
	check(store.inspect().get("status") == "EMPTY", "Absent slot is empty, without creating a new Campaign")
	check(store.save_snapshot(snapshot), "First snapshot commits: " + store.error_message)
	check(store.inspect().get("snapshot") == snapshot, "Committed snapshot reads identically")
	var baseline: Dictionary = store.inspect()
	for fault: String in ["before_write", "after_write", "before_commit"]:
		store.fault_at = fault
		var candidate := snapshot.duplicate(true)
		candidate.run.supply.currency = 5
		check(not store.save_snapshot(candidate), "Injected storage failure is reported: " + fault)
		store.fault_at = ""
		check(store.inspect() == baseline, "Previous committed snapshot survives failure: " + fault)
	var candidate := snapshot.duplicate(true)
	candidate.run.supply.currency = 7
	store.fault_at = "after_commit"
	check(not store.save_snapshot(candidate), "Process interruption after commit is reported")
	store.fault_at = ""
	var reopened := Store.new(store.directory)
	check(reopened.inspect().get("snapshot") == candidate, "New service observes fully committed generation after interruption")
	var replacement := snapshot.duplicate(true)
	replacement.campaign_id = "SECOND-CAMPAIGN"
	replacement.controller.meta_run_token = replacement.campaign_id
	check(not store.save_snapshot(replacement), "New Campaign cannot silently replace active Campaign")
	check(store.save_snapshot(replacement, true), "Explicit replacement creates a new generation")
	check(not store.delete_active(replacement.campaign_id, false), "Deletion requires confirmation")
	check(store.delete_active(replacement.campaign_id, true), "Confirmed deletion commits tombstone")
	check(Store.new(store.directory).inspect().get("status") == "DELETED", "Tombstone prevents revival of earlier active snapshots")
	check(not store.save_snapshot(replacement, true), "Deleted identity cannot be reactivated")
	check(store.save_snapshot(snapshot, true), "New identity can start after deletion")
	check(store.close_campaign(snapshot.campaign_id) and store.close_campaign(snapshot.campaign_id), "Closing is idempotent")
	check(Store.new(store.directory).inspect().get("status") == "CLOSED", "Closed Campaign remains closed after reopening")
	var damaged := Store.new(report_path.get_base_dir().path_join("corrupt-slot"))
	check(damaged.save_snapshot(snapshot), "Create recovery baseline")
	var next := snapshot.duplicate(true); next.run.supply.currency = 8
	check(damaged.save_snapshot(next), "Create second valid generation")
	var latest := damaged.directory.path_join(damaged._committed_files()[0])
	_write(latest, "{broken-json")
	check(damaged.inspect().is_empty() and not damaged.error_message.is_empty(), "Corruption displays error instead of silently changing state")
	check(FileAccess.get_file_as_string(latest) == "{broken-json", "Damaged source is retained byte for byte")
	check(not damaged.save_snapshot(snapshot), "Normal autosave cannot overwrite a corrupt slot")
	check(damaged.inspect(true).get("snapshot") == snapshot, "Explicit recovery offers previous valid snapshot")
	check(damaged.save_snapshot(snapshot, false, true), "Confirmed recovery commits new generation while preserving corruption")
	check(FileAccess.get_file_as_string(latest) == "{broken-json", "Recovery preserves damaged evidence")
	for iteration: int in 1000:
		check(Store.new(damaged.directory).inspect().get("snapshot") == snapshot, "Independent service disk read and validation %d" % iteration)
	var future := Store.new(report_path.get_base_dir().path_join("future-slot"))
	check(future.save_snapshot(snapshot), "Future version protection baseline")
	latest = future.directory.path_join("00000000000000000002.json")
	_write(latest, JSON.stringify({"storage_version": 99, "payload": "", "sha256": ""}))
	check(future.inspect(true).is_empty() and future.read_only, "Unknown future storage version blocks fallback")
	check(not future.save_snapshot(snapshot, true, true), "Unknown future storage version blocks all writes")
	check(not future.delete_corrupt(true), "Unknown future storage version cannot be discarded by an older client")
	var broken := Store.new(report_path.get_base_dir().path_join("all-broken"))
	check(broken.save_snapshot(snapshot), "All-corrupt fixture starts with a valid record")
	var broken_path := broken.directory.path_join(broken._committed_files()[0])
	_write(broken_path, "broken")
	check(not broken.delete_corrupt(false), "Corrupt entry deletion still requires confirmation")
	check(broken.delete_corrupt(true) and broken.inspect().get("status") == "DELETED", "Confirmed deletion removes unusable continue entry with a tombstone")
	check(FileAccess.get_file_as_string(broken_path) == "broken", "Confirmed deletion preserves corrupted original for diagnosis")
	check(broken.save_snapshot(snapshot, true), "New Campaign can start after all-corrupt entry deletion")
	var inaccessible_path := report_path.get_base_dir().path_join("a-file-not-directory")
	_write(inaccessible_path, "preserved")
	var inaccessible := Store.new(inaccessible_path.path_join("slot"))
	check(not inaccessible.save_snapshot(snapshot), "Filesystem failure returns explicit error")
	check(FileAccess.get_file_as_string(inaccessible_path) == "preserved", "Filesystem failure preserves existing file")
	var result := {"passed": failures.is_empty(), "checks": checks, "failures": failures,
		"read_validation_iterations": 1000, "scope": "IMMUTABLE_GENERATION_STORAGE"}
	_write(report_path, JSON.stringify(result, "\t"))
	print(JSON.stringify(result))
	quit(0 if failures.is_empty() else 1)


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: check(false, "Cannot create isolated fixture " + path); return
	file.store_string(content)
	file.close()

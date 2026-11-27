extends SceneTree

const Store = preload("res://meta/meta_store.gd")
const Ownership = preload("res://meta/character_ownership_manager.gd")

class RemovedSourceStore extends "res://meta/meta_store.gd":
	var remove_temporary: bool = false
	func _read(path: String) -> RefCounted:
		var loaded: RefCounted = super._read(path)
		if remove_temporary and path == save_path + ".tmp":
			DirAccess.rename_absolute(path, path + ".controlled-retained")
		return loaded

var report_path: String = ""
var checks: int = 0
var failures: Array[String] = []


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
	_run.call_deferred()


func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition: failures.append(description)


func _run() -> void:
	var evidence: String = ProjectSettings.globalize_path(report_path.get_base_dir()).simplify_path()
	if report_path.is_empty() or not evidence.replace("\\", "/").contains("/reports/stage16a/"):
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute(evidence)
	var store := RemovedSourceStore.new(evidence.path_join("meta.json"), true)
	check(Ownership.new(store).open(), "Create an actual initialized isolated Meta2 through original ownership")
	var before: Dictionary = store.state.export_data()
	var original_hash: String = FileAccess.get_sha256(store.save_path)
	var candidate: Dictionary = before.duplicate(true)
	candidate.currency.research_points += 1
	store.remove_temporary = true
	var saved: bool = store.save_data(candidate)
	var existed_after_failure: bool = FileAccess.file_exists(store.save_path)
	var backup_hash: String = FileAccess.get_sha256(store.save_path + ".bak")
	var error_after_failure: String = store.error_message
	check(not saved and error_after_failure.contains("无法替换"), "A removed temporary source fails the actual final rename after complete readback")
	check(store.state.export_data() == before, "A failed final rename does not publish the candidate State")
	check(backup_hash == original_hash, "The existing backup retains every original committed byte")
	check(FileAccess.file_exists(store.save_path + ".tmp.controlled-retained"), "The injected source movement retains the attempted complete candidate")
	store.remove_temporary = false
	var recovered: bool = store.load_state()
	check(recovered and store.state.export_data() == before, "Once the injected fault stops, the normal loader restores the exact previous complete values")
	check(FileAccess.file_exists(store.save_path), "Recovery recreates the formal main fixture")
	var recovered_hash: String = FileAccess.get_sha256(store.save_path)
	var previous_hash: String = recovered_hash
	check(store.save_data(candidate), "A subsequent unobstructed save completes through the actual transaction")
	check(FileAccess.get_sha256(store.save_path + ".bak") == previous_hash, "Successful replacement retains exact previous bytes rather than comparing untyped parsed JSON")
	var backup: RefCounted = store._read(store.save_path + ".bak")
	check(backup != null and backup.export_data() == before, "The backup also passes complete strict import and retains all normalized values")
	var result: Dictionary = {"passed": failures.is_empty(), "complete": true, "checks": checks, "failures": failures,
		"observations": {"system": OS.get_name(), "main_present_after_removed_source_rename_failure": existed_after_failure,
			"original_sha256": original_hash, "backup_after_failure_sha256": backup_hash,
			"failure_message": error_after_failure, "recovered": recovered, "recovered_sha256": recovered_hash,
			"fault_disabled_before_recovery": true, "scope": "Controlled external removal of temporary source; unchanged before/after protocol comparison, not normal save timing"}}
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "\t"))
	file.close()
	quit(0 if failures.is_empty() else 1)

extends SceneTree

const Meta = preload("res://meta/meta_state.gd")
const Store = preload("res://meta/meta_store.gd")
const Ownership = preload("res://meta/character_ownership_manager.gd")

class CountingStore extends "res://meta/meta_store.gd":
	var remembered: int = 0
	var temporary_reads: int = 0

	func _remember_validated_cache(fingerprint: String, validated: RefCounted) -> void:
		remembered += 1
		super._remember_validated_cache(fingerprint, validated)

	func _read(path: String) -> RefCounted:
		if path == save_path + ".tmp": temporary_reads += 1
		return super._read(path)

class CorruptTemporaryStore extends CountingStore:
	var corrupt_temporary: bool = false

	func _read(path: String) -> RefCounted:
		if corrupt_temporary and path == save_path + ".tmp":
			var file := FileAccess.open(path, FileAccess.WRITE)
			file.store_string("{CONTROLLED_TEMPORARY_CORRUPTION")
			file.close()
		return super._read(path)

class InterruptRenameStore extends CountingStore:
	var interrupt_rename: bool = false

	func _read(path: String) -> RefCounted:
		var loaded: RefCounted = super._read(path)
		if interrupt_rename and path == save_path + ".tmp":
			DirAccess.rename_absolute(path, path + ".controlled-retained")
		return loaded

var results: Array[Dictionary] = []
var failures: int = 0
var report_path: String = ""
var python_path: String = ""
var evidence_root: String = ""
var observations: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
		if argument.begins_with("--python="): python_path = argument.trim_prefix("--python=")
	if report_path.is_empty(): quit(1); return
	evidence_root = ProjectSettings.globalize_path(report_path.get_base_dir()).simplify_path()
	var allowed: String = ProjectSettings.globalize_path("res://../reports/stage16a/").simplify_path()
	check(evidence_root.replace("\\", "/").begins_with(allowed.replace("\\", "/").trim_suffix("/") + "/"), "All cache evidence and controlled Meta profiles remain below reports/stage16a")
	if failures > 0: quit(1); return
	check(DirAccess.make_dir_recursive_absolute(evidence_root) == OK, "Evidence directory is writable")
	check(not python_path.is_empty() and FileAccess.file_exists(python_path), "An explicitly supplied Python interpreter is available only for controlled fixture timestamp restoration")
	if failures > 0: _finish(); return
	_exact_bytes_and_public_mutation()
	_changed_bytes_same_length_and_time()
	_context_and_instance_isolation()
	_encoding_contract()
	_recovery_contract()
	await _read_failure_contract()
	_future_versions()
	_migration_contract()
	_atomic_failures()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Cache checks leave no orphan nodes")
	_finish()


func _new_store(key: String) -> CountingStore:
	var store := CountingStore.new(evidence_root.path_join(key + ".json"), true)
	check(Ownership.new(store).open(), "Actual initialized permanent profile is available: " + key)
	return store


func _exact_bytes_and_public_mutation() -> void:
	var store := _new_store("same-bytes")
	var expected: Dictionary = store.state.export_data()
	var fingerprint: String = FileAccess.get_sha256(store.save_path)
	var remembered_before: int = store.remembered
	var first_state: RefCounted = store.state
	check(store._validated_cache_hash == fingerprint and not store._validated_cache_data.is_empty(), "Committed Meta2 seeds one cache entry with the actual on-disk byte SHA256")
	for index: int in 10:
		check(store.load_state() and store.state.export_data() == expected, "Exact full file bytes retain identical imported data: %d" % index)
	check(store.remembered == remembered_before and store.state != first_state, "Exact-byte reads reuse strict validation and still construct new State objects")
	store.state.data.currency.research_points = 999
	var id: String = store.state.data.kennel_data.persistent_dogs.keys()[0]
	store.state.data.kennel_data.persistent_dogs[id].display_name = "CONTROLLED_PUBLIC_MUTATION"
	var exported: Dictionary = store.state.export_data()
	exported.kennel_data.persistent_dogs[id].base_stats.max_hp = 999
	check(store.load_state() and store.state.export_data() == expected, "Public State, nested dogs and exported dictionaries cannot mutate the private validated document")
	check(store.remembered == remembered_before and FileAccess.get_sha256(store.save_path) == fingerprint, "Restoring public mutation uses the isolated cache without changing committed bytes")
	var candidate: Dictionary = expected.duplicate(true)
	candidate.currency.research_points = 7
	var temporary_before: int = store.temporary_reads
	check(store.save_data(candidate) and store.temporary_reads == temporary_before + 1, "Every save still reads and strictly imports the temporary file")
	check(store._validated_cache_hash == FileAccess.get_sha256(store.save_path), "Only the successfully renamed committed document seeds the updated cache")
	check(FileAccess.get_sha256(store.save_path + ".bak") == fingerprint, "Successful replacement preserves every original committed backup byte")
	var backup: RefCounted = store._read(store.save_path + ".bak")
	check(backup != null and backup.export_data() == expected, "The complete backup passes strict import and retains the previous normalized balance and receipt snapshot")
	observations["same_bytes"] = {"repeated_reads": 10, "public_nested_mutation_checked": true, "temporary_readback_observed": true}


func _changed_bytes_same_length_and_time() -> void:
	var store := _new_store("same-length-time")
	var data: Dictionary = store.state.export_data()
	data.currency.research_points = 7
	check(store.save_data(data), "Single-digit currency creates the controlled same-length source")
	var original_text: String = FileAccess.get_file_as_string(store.save_path)
	var changed: Dictionary = data.duplicate(true)
	changed.currency.research_points = 8
	var replacement: String = JSON.stringify(changed, "\t")
	var original_time: int = FileAccess.get_modified_time(store.save_path)
	check(replacement.to_utf8_buffer().size() == original_text.to_utf8_buffer().size() and replacement != original_text, "The legal replacement differs while retaining exact byte length")
	check(_write(store.save_path, replacement.to_utf8_buffer()) and _restore_mtime(store.save_path, original_time), "External legal replacement restores the original filesystem timestamp")
	var remembered_before: int = store.remembered
	check(store.load_state() and store.state.data.currency.research_points == 8 and store.remembered == remembered_before + 1, "Different SHA256 forces strict import despite unchanged length and mtime")
	var invalid: String = replacement.replace('"research_points": 8', '"research_points": "')
	check(invalid.length() == replacement.length() and invalid != replacement, "Invalid same-length JSON replacement is concrete")
	check(_write(store.save_path, invalid.to_utf8_buffer()) and _restore_mtime(store.save_path, original_time), "Invalid replacement preserves the same controlled length and timestamp")
	check(store._read(store.save_path) == null and store._validated_cache_data.is_empty(), "Changed invalid bytes cannot return a previously cached valid State")
	check(FileAccess.get_file_as_string(store.save_path) == invalid, "Direct strict read rejection preserves the corrupted source bytes")
	observations["same_length_mtime"] = {"timestamp_unix": original_time, "byte_length": replacement.to_utf8_buffer().size(), "legal_and_invalid_replacements": true}


func _context_and_instance_isolation() -> void:
	var store := _new_store("context-isolation")
	var expected: Dictionary = store.state.export_data()
	var remembered_before: int = store.remembered
	store._migration_namespace = "CONTROLLED_CONTEXT_CHANGED"
	check(store.load_state() and store.remembered == remembered_before + 1 and store.state.export_data() == expected, "A changed migration namespace invalidates validation reuse without altering data")
	remembered_before = store.remembered
	store.individual_mode = false
	check(store.load_state() and store.remembered == remembered_before + 1 and store.individual_mode, "A changed individual mode takes the full import path and preserves Meta2 promotion")
	remembered_before = store.remembered
	store.migration_identity_path += ".changed-context"
	check(store.load_state() and store.remembered == remembered_before + 1, "A changed migration identity configuration invalidates validation reuse")
	var other := CountingStore.new(store.save_path, true)
	check(other._validated_cache_data.is_empty() and other.load_state() and other.remembered == 1, "A separate Store starts cold and strictly imports its own independent cache")
	other.state.data.currency.research_points = 123
	check(store.load_state() and store.state.export_data() == expected, "Another instance's public mutation cannot affect the first instance")
	var new_path: String = evidence_root.path_join("context-isolation-other-path.json")
	check(DirAccess.copy_absolute(store.save_path, new_path) == OK, "A same-byte alternate main path is present")
	remembered_before = store.remembered
	store.save_path = new_path
	check(store.load_state() and store.remembered == remembered_before + 1, "A different main save path cannot borrow the prior path's validation entry")


func _encoding_contract() -> void:
	var store := _new_store("encoding")
	var expected: Dictionary = store.state.export_data()
	var canonical: String = JSON.stringify(expected, "\t")
	for variant_text: String in [canonical, canonical.replace("\n", "\r\n")]:
		for with_bom: bool in [false, true]:
			var bytes: PackedByteArray = PackedByteArray([239, 187, 191]) if with_bom else PackedByteArray()
			bytes.append_array(variant_text.to_utf8_buffer())
			check(_write(store.save_path, bytes), "Controlled UTF-8 / BOM / CRLF variant is written")
			var original_reader := FileAccess.open(store.save_path, FileAccess.READ)
			var previous_decoder: String = original_reader.get_as_text()
			original_reader.close()
			check(previous_decoder == bytes.get_string_from_utf8(), "Current-engine get_as_text and raw-byte decoding preserve identical BOM and newline semantics")
			check(store.load_state() and store.state.export_data() == expected and store._validated_cache_hash == FileAccess.get_sha256(store.save_path), "Encoding variant retains full strict Meta data and actual byte fingerprint")
	observations["encoding"] = {"utf8_lf": true, "utf8_crlf": true, "bom_lf": true, "bom_crlf": true, "engine_source_commit": "ed1daf0bf"}


func _recovery_contract() -> void:
	var store := _new_store("missing-main")
	var expected: Dictionary = store.state.export_data()
	check(store.preserve_current_recovery_backup(), "The actual archival API preserves a validated complete recovery backup")
	check(store.load_state() and not store._validated_cache_data.is_empty(), "Missing-main recovery begins with a populated validated cache")
	var absent: String = store.save_path + ".controlled-absent"
	check(DirAccess.rename_absolute(store.save_path, absent) == OK, "The controlled main is retained under another name to exercise missing-main recovery")
	check(store.load_state() and store.state.export_data() == expected and store.recovery_message.contains("有效备份"), "A cache cannot mask missing main; strict backup recovery re-commits the exact snapshot")
	check(store._validated_cache_hash == FileAccess.get_sha256(store.save_path), "Recovered and atomically re-committed main receives its own cache fingerprint")
	var corrupt := _new_store("corrupt-main")
	var corrupt_expected: Dictionary = corrupt.state.export_data()
	check(corrupt.preserve_current_recovery_backup(), "Corruption recovery has a real complete backup")
	check(corrupt.load_state() and not corrupt._validated_cache_data.is_empty(), "Corrupt-main recovery begins with a populated validated cache")
	check(_write(corrupt.save_path, "{CONTROLLED_CORRUPTION".to_utf8_buffer()), "A corrupted controlled main replaces the previously cached file")
	check(corrupt.load_state() and corrupt.state.export_data() == corrupt_expected and corrupt.recovery_message.contains("损坏存档已保留"), "Changed corrupt bytes are preserved and recover through existing backup logic")
	var read_failed := _new_store("read-failed")
	var original_path: String = read_failed.save_path
	check(DirAccess.rename_absolute(original_path, original_path + ".controlled-retained") == OK and DirAccess.make_dir_recursive_absolute(original_path) == OK, "A controlled path obstruction retains the original main bytes")
	check(_write(original_path.path_join("controlled-obstruction.txt"), "CONTROLLED_NONEMPTY_DIRECTORY".to_utf8_buffer()), "The controlled obstruction cannot be removed as an empty directory during replacement")
	check(not read_failed.load_state() and read_failed._validated_cache_data.is_empty(), "An unavailable or obstructed main cannot return cached success")
	check(not FileAccess.get_sha256(original_path + ".controlled-retained").is_empty(), "Read obstruction leaves the retained original fixture intact")


func _future_versions() -> void:
	for schema: String in ["meta", "kennel", "research", "build", "content"]:
		var store := _new_store("future-" + schema)
		var changed: Dictionary = store.state.export_data()
		match schema:
			"meta": changed.meta_version = 99
			"kennel": changed.kennel_data.kennel_version = 99
			"research": changed.skill_research.version = 99
			"build": changed.build_data.version = 99
			"content": changed.content_research.version = 99
		var serialized: String = JSON.stringify(changed, "\t")
		check(_write(store.save_path, serialized.to_utf8_buffer()), "Controlled future version replaces cached bytes: " + schema)
		check(not store.load_state() and store.read_only and store._validated_cache_data.is_empty(), "Unknown future schema bypasses no strict protection: " + schema)
		check(FileAccess.get_file_as_string(store.save_path) == serialized and not store.save_data(Meta.defaults(true)), "Future version remains unchanged and rejects subsequent write: " + schema)


func _read_failure_contract() -> void:
	var store := _new_store("locked-read")
	var before_hash: String = FileAccess.get_sha256(store.save_path)
	var ready: String = store.save_path + ".lock-ready"
	var release: String = store.save_path + ".lock-release"
	var code: String = "\n".join([
		"import ctypes,sys,time",
		"from ctypes import wintypes",
		"from pathlib import Path",
		"kernel=ctypes.WinDLL('kernel32',use_last_error=True)",
		"kernel.CreateFileW.argtypes=[wintypes.LPCWSTR,wintypes.DWORD,wintypes.DWORD,wintypes.LPVOID,wintypes.DWORD,wintypes.DWORD,wintypes.HANDLE]",
		"kernel.CreateFileW.restype=wintypes.HANDLE",
		"kernel.CloseHandle.argtypes=[wintypes.HANDLE]",
		"handle=kernel.CreateFileW(sys.argv[1],0x80000000,0,None,3,0x80,None)",
		"if handle == wintypes.HANDLE(-1).value: raise SystemExit(2)",
		"try:",
		"    Path(sys.argv[2]).write_text('READY',encoding='utf-8')",
		"    deadline=time.monotonic()+10",
		"    while time.monotonic()<deadline and not Path(sys.argv[3]).exists(): time.sleep(0.01)",
		"finally: kernel.CloseHandle(handle)"
	])
	var helper_pid: int = OS.create_process(python_path, ["-c", code, store.save_path, ready, release], false)
	check(helper_pid > 0, "A tracked background helper can exclusively lock only the controlled fixture")
	if helper_pid <= 0: return
	var deadline: int = Time.get_ticks_msec() + 3000
	while not FileAccess.file_exists(ready) and OS.is_process_running(helper_pid) and Time.get_ticks_msec() < deadline:
		await process_frame
	var locked: bool = FileAccess.file_exists(ready) and FileAccess.get_file_as_string(ready) == "READY" and OS.is_process_running(helper_pid)
	check(locked, "The report-only fixture is confirmed exclusively locked before the read attempt")
	if locked:
		check(FileAccess.file_exists(store.save_path) and not store.load_state() and store.read_only and store._validated_cache_data.is_empty(), "An actual existing file that cannot be opened never returns cached success or falls back to an older backup")
	check(_write(release, "RELEASE".to_utf8_buffer()), "The controlled lock helper receives its explicit release marker")
	deadline = Time.get_ticks_msec() + 3000
	while OS.is_process_running(helper_pid) and Time.get_ticks_msec() < deadline:
		await process_frame
	var exited: bool = not OS.is_process_running(helper_pid)
	if not exited: OS.kill(helper_pid)
	check(exited, "The tracked lock helper exits normally without leaving a background process")
	check(FileAccess.get_sha256(store.save_path) == before_hash and store.load_state(), "Releasing the controlled read lock preserves the committed bytes and allows a fresh strict read")


func _migration_contract() -> void:
	var path: String = evidence_root.path_join("legacy-migration.json")
	var legacy := CountingStore.new(path, false)
	check(Ownership.new(legacy).open() and legacy.state.data.meta_version == Meta.LEGACY_VERSION and legacy._validated_cache_data.is_empty(), "Legacy Meta1 profile remains uncached")
	var old_bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var old_hash: String = FileAccess.get_sha256(path)
	check(legacy.load_state() and legacy._validated_cache_data.is_empty(), "Repeated legacy reads cannot skip original legacy validation")
	var migrated := CountingStore.new(path, true)
	check(Ownership.new(migrated).open() and migrated.state.data.meta_version == Meta.VERSION, "Actual ownership opening performs normal Meta1 to Meta2 migration")
	check(not migrated.migration_backup_path.is_empty() and FileAccess.get_sha256(migrated.migration_backup_path) == old_hash, "Migration preserves and verifies the exact original legacy backup")
	var identity_hash: String = FileAccess.get_sha256(migrated.migration_identity_path)
	check(not identity_hash.is_empty() and migrated._validated_cache_hash == FileAccess.get_sha256(path), "Migration receipt exists before committed Meta2 becomes reusable")
	var expected: Dictionary = migrated.state.export_data()
	check(_write(path, old_bytes), "The exact retained legacy fixture replaces the cached Meta2 main")
	check(migrated.load_state() and migrated.state.export_data() == expected and FileAccess.get_sha256(migrated.migration_identity_path) == identity_hash, "Legacy replacement cannot hit Meta2 cache and reuses the original stable migration identity")
	var blocked_path: String = evidence_root.path_join("legacy-blocked-identity.json")
	check(_write(blocked_path, old_bytes) and _write(blocked_path + ".individual-migration.json", '{"version":99}'.to_utf8_buffer()), "Unsupported migration identity fixture is isolated")
	var blocked := CountingStore.new(blocked_path, true)
	check(not blocked.load_state() and blocked.read_only and blocked._validated_cache_data.is_empty() and FileAccess.get_file_as_bytes(blocked_path) == old_bytes, "Invalid migration identity remains read-only with original legacy bytes untouched")


func _atomic_failures() -> void:
	var rejected := _new_store("invalid-candidate")
	var before: Dictionary = rejected.state.export_data()
	var before_hash: String = FileAccess.get_sha256(rejected.save_path)
	var invalid: Dictionary = before.duplicate(true)
	invalid.currency.research_points = -1
	check(not rejected.save_data(invalid) and rejected.state.export_data() == before and FileAccess.get_sha256(rejected.save_path) == before_hash and rejected._validated_cache_data.is_empty(), "Invalid candidate leaves committed state and bytes intact and cannot seed cache")
	var temp := CorruptTemporaryStore.new(evidence_root.path_join("corrupt-temporary.json"), true)
	check(Ownership.new(temp).open(), "Corrupt-temporary fixture initializes normally")
	before = temp.state.export_data()
	before_hash = FileAccess.get_sha256(temp.save_path)
	var candidate: Dictionary = before.duplicate(true)
	candidate.currency.research_points = 17
	temp.corrupt_temporary = true
	check(not temp.save_data(candidate) and temp.temporary_reads >= 1, "A corrupted temporary file fails its strict readback")
	check(temp.state.export_data() == before and FileAccess.get_sha256(temp.save_path) == before_hash and temp._validated_cache_data.is_empty(), "Uncommitted temporary candidate never appears in state or cache")
	temp.corrupt_temporary = false
	check(temp.load_state() and temp.state.export_data() == before, "Read after failed temporary verification returns the actual previous committed file")
	var failed := InterruptRenameStore.new(evidence_root.path_join("interrupted-rename.json"), true)
	check(Ownership.new(failed).open(), "Interrupted-rename fixture initializes normally")
	before = failed.state.export_data()
	before_hash = FileAccess.get_sha256(failed.save_path)
	candidate = before.duplicate(true)
	candidate.currency.research_points = 19
	failed.interrupt_rename = true
	check(not failed.save_data(candidate) and failed.error_message.contains("无法替换"), "A controlled retained temporary file interrupts final rename after strict readback and backup")
	observations["removed_source_rename_failure"] = {"main_present_after_failure": FileAccess.file_exists(failed.save_path), "fault_disabled_before_recovery": true,
		"before_after_original_protocol_evidence": "fix-cache/rename-original-headless and rename-cache-headless"}
	check(failed.state.export_data() == before and failed._validated_cache_data.is_empty(), "Interrupted rename cannot publish candidate State or seed cache")
	check(FileAccess.get_sha256(failed.save_path + ".bak") == before_hash, "The recovery backup remains the previous complete committed snapshot after interrupted rename")
	var retained_backup: RefCounted = failed._read(failed.save_path + ".bak")
	check(retained_backup != null and retained_backup.export_data() == before, "The retained original backup remains fully strict-importable after the Windows rename failure")
	failed.interrupt_rename = false
	check(failed.load_state() and failed.state.export_data() == before, "Once the injected fault stops, the unchanged recovery path restores the exact previous committed values")
	check(failed._validated_cache_hash == FileAccess.get_sha256(failed.save_path), "Only the strictly recovered and successfully committed main can refill the cache")
	var cannot_write := _new_store("unwritable-temporary")
	before = cannot_write.state.export_data()
	before_hash = FileAccess.get_sha256(cannot_write.save_path)
	check(DirAccess.make_dir_recursive_absolute(cannot_write.save_path + ".tmp") == OK, "A controlled temporary path obstruction is present")
	check(not cannot_write.save_data(before) and cannot_write.state.export_data() == before and FileAccess.get_sha256(cannot_write.save_path) == before_hash and cannot_write._validated_cache_data.is_empty(), "Failure to open temporary output preserves actual state and committed file and clears reuse")


func _write(path: String, bytes: PackedByteArray) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_buffer(bytes)
	file.flush()
	var error: Error = file.get_error()
	file.close()
	return error == OK


func _restore_mtime(path: String, stamp: int) -> bool:
	var output: Array = []
	var code: String = "import os,sys; p=sys.argv[1]; t=int(sys.argv[2]); os.utime(p,(t,t))"
	var status: int = OS.execute(python_path, ["-c", code, path, str(stamp)], output, true)
	return status == 0 and FileAccess.get_modified_time(path) == stamp


func check(passed: bool, label: String) -> void:
	results.append({"passed": passed, "label": label})
	if not passed:
		failures += 1
		print("FAIL: " + label)


func _finish() -> void:
	var file := FileAccess.open(report_path, FileAccess.WRITE)
	if file == null: quit(1); return
	file.store_string(JSON.stringify({"passed": failures == 0, "checks": results.size(), "failures": failures, "results": results,
		"observations": observations, "complete": true, "fixture": "CONTROLLED_REPORT_ONLY_META_FILES; NO_PLAYER_SAVE_ACCESS"}, "\t"))
	file.close()
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

extends "res://tests/stage16a_performance_checks.gd"

const MetaStateData = preload("res://meta/meta_state.gd")
const BuildValidation = preload("res://meta/build_validation_service.gd")
var call_trace: CallTrace
var counted_store: CountingStore


class CallTrace extends RefCounted:
	var active: bool = false
	var events: Array[Dictionary] = []
	var stack: Array[int] = []
	var serial: int = 0

	func reset() -> void:
		events.clear()
		stack.clear()
		serial = 0
		active = true

	func begin(method: String, detail: String = "") -> Dictionary:
		if not active: return {}
		serial += 1
		var event: Dictionary = {"id": serial, "parent_id": stack.back() if not stack.is_empty() else 0,
			"depth": stack.size(), "method": method, "detail": detail, "start_usec": Time.get_ticks_usec()}
		stack.append(serial)
		return event

	func finish(event: Dictionary, success: bool) -> void:
		if event.is_empty(): return
		event["inclusive_usec"] = Time.get_ticks_usec() - int(event.start_usec)
		event["success"] = success
		stack.pop_back()
		events.append(event)

	func export_data() -> Dictionary:
		var methods: Dictionary = {}
		for event: Dictionary in events:
			var method: String = event.method
			if not methods.has(method): methods[method] = {"calls": 0, "inclusive_usec": 0, "maximum_usec": 0, "failures": 0}
			methods[method].calls += 1
			methods[method].inclusive_usec += int(event.inclusive_usec)
			methods[method].maximum_usec = maxi(int(methods[method].maximum_usec), int(event.inclusive_usec))
			methods[method].failures += 0 if event.success else 1
		return {"methods": methods, "events": events.duplicate(true), "timing_scope": "Inclusive nested calls overlap and must not be added; ordered IDs and parent IDs identify nesting"}


class CountingStore extends "res://meta/meta_store.gd":
	var trace: CallTrace

	func load_state() -> bool:
		var event: Dictionary = trace.begin("MetaStore.load_state") if trace != null else {}
		var success: bool = super.load_state()
		if trace != null: trace.finish(event, success)
		return success

	func save_data(candidate: Dictionary) -> bool:
		var event: Dictionary = trace.begin("MetaStore.save_data") if trace != null else {}
		var success: bool = super.save_data(candidate)
		if trace != null: trace.finish(event, success)
		return success

	func _read(path: String) -> RefCounted:
		var event: Dictionary = trace.begin("MetaStore._read", path) if trace != null else {}
		var result: RefCounted = super._read(path)
		if trace != null: trace.finish(event, result != null)
		return result


func _run() -> void:
	check(not report_path.is_empty() and sample_count >= 1 and dog_count in [4, 50, 100, 500], "Breakdown uses an isolated report and explicit roster/sample sizes")
	if not failures.is_empty(): _write_result(); quit(1); return
	root.size = requested_resolution
	sampler = Probe.FrameSampler.new()
	root.add_child(sampler)
	sampler.watch_viewport(root, "root")
	call_trace = CallTrace.new()
	await _idle_frames(8)
	await _profile("meta-breakdown")
	_expand_roster()
	_install_counting_store()
	var permanent_before: Dictionary = screen.meta.state_data()
	var original_fingerprint: String = FileAccess.get_sha256(screen.meta_save_path)
	for sample: int in sample_count:
		await _tracked("kennel_open", sample, "KENNEL", func() -> void: screen.open_kennel())
		check(screen.kennel_ui.character_list.item_count == dog_count + 16, "Instrumented kennel still displays the complete roster")
		screen.kennel_ui.hide()
		await _tracked("build_open", sample, "BUILD", func() -> void: screen.open_build_editor())
		check(screen.build_editor.template_selector.item_count == dog_count, "Instrumented Build still displays every permanent dog")
		screen.build_editor.hide()
		await _tracked("refresh_build_setup", sample, "BUILD_SETUP", func() -> void: screen._refresh_build_setup())
		check(screen.builds.validate(screen.builds.selected_id()).is_empty(), "Instrumented refresh retains a legal formal Build")
	check(screen.meta.state_data() == permanent_before and FileAccess.get_sha256(screen.meta_save_path) == original_fingerprint, "Read-only instrumented UI paths preserve exact permanent data and disk bytes")
	await _direct_subprocesses()
	await _tracked("run_start", 0, "CAMPAIGN_MAP", func() -> bool: return screen.start_run(4242, screen.setup_ui.get_members()))
	if not await _wait_checkpoint_ready("breakdown_map_save"): return
	check(screen.save_checkpoint(), "The instrumented Campaign persists a real map checkpoint: " + screen.save_error)
	if not failures.is_empty(): await _abort_probe(); return
	for sample: int in sample_count:
		var before: Dictionary = Snapshot.capture_controller(screen)
		await _release_scene()
		screen = _fresh()
		await _idle_frames(4)
		_install_counting_store()
		await _tracked("continue_saved_run_map", sample, "RUN_RESTORE", func() -> bool: return screen.continue_saved_run())
		check(Snapshot.capture_controller(screen) == before, "Instrumented map continuation preserves the entire business snapshot")
		if not await _wait_checkpoint_ready("breakdown_restored_map:%d" % sample): return
	await _enter_battle_measured(0)
	if not await _wait_checkpoint_ready("breakdown_battle_save"): return
	check(screen.save_checkpoint(), "Instrumented actual Battle stable point saves: " + screen.save_error)
	if not failures.is_empty(): await _abort_probe(); return
	for sample: int in sample_count:
		var before: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
		await _release_scene()
		screen = _fresh()
		await _idle_frames(4)
		_install_counting_store()
		await _tracked("continue_saved_run_battle", sample, "BATTLE_RESTORE", func() -> bool: return screen.continue_saved_run())
		check(Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle)) == before, "Instrumented Battle continuation preserves business data and RNG")
	await _release_scene()
	await _idle_frames(8)
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Breakdown instrumentation releases all formal scene nodes")
	sampler.active = false
	_write_result()
	sampler.free()
	quit(0 if failures.is_empty() else 1)


func _install_counting_store() -> void:
	var previous: RefCounted = screen.meta.store
	counted_store = CountingStore.new(previous.save_path, previous.individual_mode)
	counted_store.trace = call_trace
	for field: String in ["state", "error_message", "recovery_message", "read_only", "migration_backup_path", "migration_identity_path", "_migration_namespace", "_loaded_legacy"]:
		counted_store.set(field, previous.get(field))
	screen.meta.store = counted_store
	screen.ownership.store = counted_store
	screen.research.store = counted_store
	screen.content_research.store = counted_store
	screen.builds.store = counted_store
	check(screen.meta.store == screen.ownership.store and screen.meta.store == screen.research.store and screen.meta.store == screen.content_research.store and screen.meta.store == screen.builds.store, "All actual Meta/ownership/research/content/build services share the identical counted store")
	check(screen.kennel_ui.ownership == screen.ownership and screen.build_editor.builds == screen.builds and screen.skill_lab.research == screen.research, "Existing actual UI continues to reference its unchanged formal service objects")
	check(screen.meta.store.save_path == previous.save_path and screen.meta.store.state == previous.state and screen.meta.store._migration_namespace == previous._migration_namespace, "Counter installation preserves the exact active State object, profile path and migration namespace")
	fixture_details["store_instrumentation"] = {"kind": "TEST_ONLY_SUBCLASS_SUPER_CALLS", "counts": ["MetaStore.load_state", "MetaStore._read", "MetaStore.save_data"],
		"all_services_use_same_store": true, "state_object_preserved": true,
		"unseparated": "_read includes filesystem open/read, JSON parse, full MetaState.import_data and strict Kennel validation. Static private validation phases are not rewritten or bypassed.",
		"timing_caveat": "Subclass event bookkeeping adds small probe overhead. Nested inclusive load/read/save times overlap and must not be added."}


func _tracked(operation: String, sample_index: int, scene_label: String, action: Callable) -> void:
	call_trace.reset()
	var row: Dictionary = _begin(operation, sample_index, scene_label)
	var result: Variant = action.call()
	var ended: int = Time.get_ticks_usec()
	call_trace.active = false
	row["store_call_trace"] = call_trace.export_data()
	await _end(row, ended, result == null or not result is bool or result)


func _direct_subprocesses() -> void:
	var path: String = screen.meta.store.save_path
	var text: String = FileAccess.get_file_as_string(path)
	var parser: JSON = JSON.new()
	check(parser.parse(text) == OK, "Independent sub-process measurements use the exact successfully loaded formal Meta bytes")
	var raw: Variant = parser.data
	for sample: int in sample_count:
		await _tracked("meta_read_full_combined", sample, "META_READ_VALIDATE", func() -> bool: return counted_store._read(path) != null)
		await _measure("meta_filesystem_read_only", sample, "META_IO", func() -> bool:
			var file: FileAccess = FileAccess.open(path, FileAccess.READ)
			if file == null: return false
			var content: String = file.get_as_text()
			file.close()
			return content == text)
		await _measure("meta_json_parse_only", sample, "META_JSON", func() -> bool:
			var decoder: JSON = JSON.new()
			return decoder.parse(text) == OK)
		await _measure("meta_state_import_validate", sample, "META_IMPORT_VALIDATE", func() -> bool:
			var imported: RefCounted = MetaStateData.new(true)
			return imported.import_data(raw))
		await _measure("meta_state_export", sample, "META_EXPORT", func() -> Dictionary: return screen.meta.store.state.export_data())
		await _measure("build_permissions_full_roster", sample, "BUILD_PERMISSIONS", func() -> bool:
			var permissions: Dictionary = BuildValidation.permissions(screen.meta.store.state.data)
			return permissions.individual_dogs.size() == dog_count)
	fixture_details["independent_subprocesses"] = {"method": "Same frozen raw file and parsed dictionary; fresh JSON decoder/import target for each sample; no production function rewritten",
		"comparability": "Independent trials estimate component cost and cannot be arithmetically subtracted from another trial to claim exact exclusive production time",
		"filesystem_read_only_scope": "File open + cached disk bytes + UTF-8 text conversion + equality check; not uncached hardware latency",
		"static_validation": "MetaState.import_data includes unchanged plain-value traversal, normalization, defaults, strict research/build/kennel/reward checks"}

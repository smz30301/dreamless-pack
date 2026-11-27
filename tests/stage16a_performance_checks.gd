extends "res://tests/normal_individual_survival_checks.gd"

const Probe = preload("res://tests/stage16a_probe_support.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const KennelValidation = preload("res://meta/kennel_state.gd")
var part: String = "roster"
var sample_count: int = 10
var dog_count: int = 4
var requested_resolution: Vector2i = Vector2i(1152, 648)
var skip_presentation: bool = false
var use_autosave: bool = true
var stress_iterations: int = 100
var observations: Array[Dictionary] = []
var sampler: Probe.FrameSampler
var profile_serial: int = 0
var measurement_serial: int = 0
var fixture_details: Dictionary = {}
var preparation_waits: Array[Dictionary] = []

var _initial_meta_info16: Dictionary = {}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--report="): report_path = argument.trim_prefix("--report=")
		elif argument.begins_with("--report-dir="): report_path = argument.trim_prefix("--report-dir=").path_join("checks.json")
		elif argument.begins_with("--part="): part = argument.trim_prefix("--part=")
		elif argument.begins_with("--samples="): sample_count = int(argument.trim_prefix("--samples="))
		elif argument.begins_with("--dogs="): dog_count = int(argument.trim_prefix("--dogs="))
		elif argument.begins_with("--animation="): skip_presentation = argument.trim_prefix("--animation=") == "skip"
		elif argument.begins_with("--autosave="): use_autosave = argument.trim_prefix("--autosave=") != "false"
		elif argument.begins_with("--stress-iterations="): stress_iterations = int(argument.trim_prefix("--stress-iterations="))
		elif argument.begins_with("--resolution="):
			var dimensions: PackedStringArray = argument.trim_prefix("--resolution=").split("x")
			if dimensions.size() == 2: requested_resolution = Vector2i(int(dimensions[0]), int(dimensions[1]))
	_run.call_deferred()


func _fresh() -> Node:
	var initial_source16: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--initial-meta="): initial_source16 = argument.trim_prefix("--initial-meta=").replace("\\", "/").simplify_path()
	var initial_data16: Dictionary = {}
	if not initial_source16.is_empty():
		var source_valid16: bool = initial_source16.is_absolute_path() and initial_source16.contains("/reports/stage16a/fixtures/") and FileAccess.file_exists(initial_source16)
		check(source_valid16, "Matched initial Meta is an explicit immutable Stage16A report fixture")
		if not source_valid16: quit(1); return null
		var hash16: String = FileAccess.get_sha256(initial_source16)
		if _initial_meta_info16.is_empty(): _initial_meta_info16 = {"source": initial_source16, "source_sha256_before": hash16, "copies": 0, "existing_profiles_preserved": 0, "copy_timing": "Fixture preparation; formal_start_setup includes this copy and validation, not an empty-profile startup comparison"}
		check(_initial_meta_info16.source == initial_source16 and _initial_meta_info16.source_sha256_before == hash16, "Frozen initial Meta bytes stay identical across all scene creations")
		var target16: String = sandbox.path_join("meta.json")
		_initial_meta_info16["current_sandbox"] = sandbox
		_initial_meta_info16["current_sandbox_seeded_now"] = false
		if not FileAccess.file_exists(target16):
			var entries16: DirAccess = DirAccess.open(sandbox)
			if entries16 != null: entries16.include_hidden = true
			var new_profile16: bool = entries16 != null and entries16.get_files().is_empty() and entries16.get_directories().is_empty()
			check(new_profile16, "Only a new empty sandbox receives initial Meta; missing active/recovery files are never replaced")
			if not new_profile16: quit(1); return null
			var parsed16: Variant = JSON.parse_string(FileAccess.get_file_as_string(initial_source16))
			check(parsed16 is Dictionary, "Matched initial Meta source decodes as a complete dictionary")
			if not parsed16 is Dictionary: quit(1); return null
			var expected16: RefCounted = preload("res://meta/meta_state.gd").new(true)
			var expected_valid16: bool = expected16.import_data(parsed16)
			check(expected_valid16, "Frozen Meta passes the complete existing MetaState import before any copy")
			if not expected_valid16: quit(1); return null
			initial_data16 = expected16.export_data()
			_initial_meta_info16["expected_uses_full_strict_normalized_import"] = true
			check(DirAccess.copy_absolute(initial_source16, target16) == OK and FileAccess.get_sha256(target16) == hash16, "New sandbox starts from exact frozen Meta bytes without regenerating or sanitizing dogs")
			_initial_meta_info16.copies += 1
			_initial_meta_info16.current_sandbox_seeded_now = true
		else:
			_initial_meta_info16.existing_profiles_preserved += 1
	var result: Node = CampaignScene.instantiate()
	result.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	result.meta_save_path = sandbox.path_join("meta.json")
	result.run_save_path = sandbox.path_join("run")
	result.autosave_enabled = use_autosave
	result.animation_settings.skip_animations = skip_presentation
	result.animation_settings.headless_realtime = true
	root.add_child(result)
	if not initial_data16.is_empty():
		check(result.ownership.open() and result.meta.state_data() == initial_data16, "Real MetaStore/Ownership strictly loads the exact frozen four-dog Meta without mutation")
		check(FileAccess.get_sha256(initial_source16) == _initial_meta_info16.source_sha256_before, "Initializing the disposable scene preserves immutable source bytes")
	return result


func _run() -> void:
	check(not report_path.is_empty(), "A report path is required; no real player profile is used")
	check(sample_count >= 1 and dog_count in [4, 50, 100, 500], "Sample count and formal roster stress size are explicit")
	check(requested_resolution in [Vector2i(1152, 648), Vector2i(1280, 800)], "Use one of the two fixed acceptance resolutions")
	check(part in ["roster", "flow", "lifecycle", "all"], "Select a supported measurement batch")
	if not failures.is_empty(): _write_result(); quit(1); return
	root.size = requested_resolution
	sampler = Probe.FrameSampler.new()
	root.add_child(sampler)
	sampler.watch_viewport(root, "root")
	await _idle_frames(8)
	if part in ["roster", "all"]: await _measure_roster()
	if part in ["flow", "all"]: await _measure_flow()
	if part in ["lifecycle", "all"]: await _measure_lifecycle()
	await _release_scene()
	await _idle_frames(8)
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "All sampled formal scenes release without orphan nodes")
	sampler.active = false
	_write_result()
	sampler.free()
	quit(0 if failures.is_empty() else 1)


func _idle_frames(count: int) -> void:
	for index: int in count: await process_frame


func _release_scene() -> void:
	if is_instance_valid(screen): screen.shutdown(); screen.free(); screen = null
	await _idle_frames(2)


func _profile(label: String) -> void:
	await _release_scene()
	profile_serial += 1
	sandbox = report_path.get_base_dir().path_join("isolated-%03d-%s" % [profile_serial, label])
	check(DirAccess.make_dir_recursive_absolute(sandbox) == OK, "Create isolated performance profile " + label)
	var started: Dictionary = _begin("formal_start_setup", profile_serial - 1, "SCENE_LOAD_AND_META_INIT", "new_profile")
	screen = _fresh()
	await _end(started, Time.get_ticks_usec(), true)
	sampler.watch_viewport(screen.battle_viewport, "battle")
	check(screen.meta.state_data().meta_version == 2 and screen.ownership.state_data().persistent_dogs.size() == 4, "New measured formal profile retains four permanent starters")


func _begin(operation: String, sample_index: int, scene_label: String, temperature: String = "warm") -> Dictionary:
	measurement_serial += 1
	var label: String = "%05d:%s:%d" % [measurement_serial, operation, sample_index]
	sampler.label = label
	return {"label": label, "operation": operation, "sample_index": sample_index, "scene": scene_label,
		"temperature": temperature, "before": Probe.monitors(), "frame_start": sampler.rows.size(),
		"started_usec": Time.get_ticks_usec(), "dogs": dog_count}


func _end(row: Dictionary, synchronous_end: int, success: bool, settle_frames: int = 4) -> void:
	row["sync_usec"] = synchronous_end - int(row.started_usec)
	row["success"] = success
	if not success and is_instance_valid(screen):
		row["failure_context"] = {"save_error": str(screen.save_error), "checkpoint_error": str(screen.checkpoint_error()),
			"validation_error": str(screen.validation_error), "save_status": str(screen.save_status.text),
			"run_store_error": str(screen.run_store.error_message), "run_phase": int(screen.run_state.run_phase) if screen.run_state != null else -1}
	await _idle_frames(settle_frames)
	row["end_to_end_usec"] = Time.get_ticks_usec() - int(row.started_usec)
	row["settle_frames"] = settle_frames
	row["frame_end"] = sampler.rows.size()
	row["after"] = Probe.monitors()
	row.erase("started_usec")
	observations.append(row)
	sampler.label = "IDLE"
	check(success, "Measured formal operation succeeds: " + str(row.operation))
	_write_result()
	if not success: await _abort_probe()


func _abort_probe() -> void:
	await _release_scene()
	sampler.active = false
	_write_result()
	quit(1)
	await process_frame


func _wait_checkpoint_ready(label: String) -> bool:
	var started: int = Time.get_ticks_usec()
	var last_error: String = ""
	for index: int in 3000:
		last_error = screen.checkpoint_error()
		if last_error.is_empty():
			preparation_waits.append({"label": label, "wait_usec": Time.get_ticks_usec() - started, "frames": index,
				"scope": "Wait for normal animation/transition readiness before a save sample; excluded from sync operation time"})
			return true
		await process_frame
	check(false, "Normal presentation reaches checkpoint readiness before " + label + ": " + last_error)
	await _abort_probe()
	return false


func _measure(operation: String, sample_index: int, scene_label: String, action: Callable, temperature: String = "warm") -> void:
	var row: Dictionary = _begin(operation, sample_index, scene_label, temperature)
	var result: Variant = action.call()
	var ended: int = Time.get_ticks_usec()
	await _end(row, ended, result == null or not result is bool or result)


func _enter_battle_measured(sample_index: int) -> void:
	var row: Dictionary = _begin("map_node_select_battle", sample_index, "BATTLE_LOAD")
	var success: bool = screen.select_route_node(screen.run_state.route_graph.layers[0][0])
	var synchronous_end: int = Time.get_ticks_usec()
	if success and is_instance_valid(screen.battle): await _stable(screen.battle)
	row["readiness_wait_usec"] = Time.get_ticks_usec() - synchronous_end
	row["readiness_condition"] = "BattleSnapshot.safe_error empty: real stable player checkpoint; normal animation and enemy delay remain enabled"
	await _end(row, synchronous_end, success and is_instance_valid(screen.battle) and BattleSnapshot.safe_error(screen.battle).is_empty())


func _expand_roster() -> void:
	var candidate: Dictionary = screen.meta.state_data()
	var dogs: Dictionary = candidate.kennel_data.persistent_dogs
	var breeds: Array = NormalCatalog.CHARACTERS.keys()
	for index: int in range(dogs.size(), dog_count):
		var id: String = "DOG_STAGE16A_%04d" % index
		dogs[id] = DogRecord.create(breeds[index % breeds.size()], id, 160000 + index, 260000 + index, "性能伙伴%04d" % index)
	var ordinal: int = 0
	for id: String in dogs:
		var dog: Dictionary = dogs[id]
		for cycle: int in 10:
			dog.adventure_history.append({"receipt_id": "ST16_HISTORY:%s:%d" % [id, cycle], "run_token": "ST16_HISTORY_%d" % cycle,
				"run_id": "ST16_HISTORY_RUN_%d" % cycle, "run_member_id": "RUN_" + id, "outcome": "RETREATED", "valid_adventure": true,
				"battles": 1, "kills": 0, "boss_battles": 0, "chapter": 1, "returned": true, "departure_reason": "",
				"display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)})
		dog.history.runs = 10
		dog.history.battles = 10
		if ordinal >= 4 and ordinal % 10 in [0, 1]:
			var event: Dictionary = {"persistent_dog_id": id, "receipt_id": "ST16_TERMINAL:" + id, "run_token": "ST16_TERMINAL",
				"run_id": "ST16_FIXTURE", "run_member_id": "RUN_" + id, "chapter": 1, "battle_id": "ST16_BATTLE",
				"reason": "CONTROLLED_PERFORMANCE_FIXTURE" if ordinal % 10 == 0 else "FLED", "display_name": dog.display_name, "base_stats": dog.base_stats.duplicate(true)}
			if ordinal % 10 == 0:
				dog.life_status = "DEAD"; dog.death_record = event; dog.history.deaths = 1
			else:
				event["recovered"] = false; event["recovery_receipt_id"] = ""
				dog.life_status = "MISSING"; dog.missing_reason = "FLED"; dog.missing_record = event; dog.history.fled = 1
		ordinal += 1
	for breed: String in breeds:
		if not candidate.kennel_data.owned_characters.has(breed): candidate.kennel_data.owned_characters.append(breed)
		if not candidate.kennel_data.discovered_characters.has(breed): candidate.kennel_data.discovered_characters.append(breed)
	check(KennelValidation.validate_individuals(candidate.kennel_data).is_empty(), "Full-history stress roster passes unchanged strict individual validation")
	check(screen.meta.store.save_data(candidate), "Full-history stress roster persists through the real atomic MetaStore")
	check(screen.meta.open(), "Full-history stress roster loads through the real integrity validator")
	fixture_details = {"dogs": dog_count, "history_rows_per_dog": 10, "total_history_rows": dog_count * 10,
		"dead": dogs.values().filter(func(dog: Dictionary) -> bool: return dog.life_status == "DEAD").size(),
		"missing": dogs.values().filter(func(dog: Dictionary) -> bool: return dog.life_status == "MISSING").size(),
		"meta_bytes": FileAccess.get_file_as_bytes(screen.meta_save_path).size(), "meta_path": screen.meta_save_path}


func _measure_roster() -> void:
	await _profile("roster")
	_expand_roster()
	var ids: Array = screen.ownership.state_data().persistent_dogs.keys()
	screen.open_build_editor()
	screen.build_editor.copy_preset()
	check(screen.build_editor.preset_selector.item_count == 2, "Measured Build switching has two distinct valid persisted presets")
	screen.build_editor.close()
	for sample: int in sample_count:
		await _measure("kennel_open", sample, "KENNEL", func() -> void: screen.open_kennel(), "resource_cold" if sample == 0 else "warm")
		check(screen.kennel_ui.character_list.item_count == dog_count + 16, "Actual kennel shows every dog and all sixteen breed templates")
		await _measure("dog_detail", sample, "KENNEL", func() -> void:
			screen.kennel_ui.selected_id = str(ids[sample % ids.size()]); screen.kennel_ui.refresh())
		await _measure("kennel_close", sample, "KENNEL", func() -> void: screen.kennel_ui.close())
		await _measure("build_open", sample, "BUILD", func() -> void: screen.open_build_editor(), "resource_cold" if sample == 0 else "warm")
		check(screen.build_editor.template_selector.item_count == dog_count, "Actual Build editor retains every permanent individual")
		await _measure("build_switch_preset", sample, "BUILD", func() -> void:
			screen.build_editor._preset_selected(sample % screen.build_editor.preset_selector.item_count))
		await _measure("build_select_skill", sample, "BUILD", func() -> void:
			screen.build_editor._skill_selected(sample % screen.build_editor.skill_list.item_count))
		await _measure("build_close", sample, "BUILD", func() -> void: screen.build_editor.close())
		await _measure("build_validation", sample, "BUILD", func() -> bool: return screen.builds.validate(screen.builds.selected_id()).is_empty())
		await _measure("meta_export", sample, "META_EXPORT", func() -> Dictionary: return screen.meta.state_data())
		var saved: Dictionary = screen.meta.state_data()
		await _measure("meta_save", sample, "META_SAVE", func() -> bool: return screen.meta.store.save_data(saved))
		await _measure("meta_load", sample, "META_LOAD", func() -> bool: return screen.meta.open())
	await _measure("run_start", 0, "CAMPAIGN_MAP", func() -> bool: return screen.start_run(4242, screen.setup_ui.get_members()), "first_run")
	for sample: int in sample_count:
		check(screen.run_state.supply.grant("ST16_CHECKPOINT_%d" % sample, "CONTROLLED_PERFORMANCE_FIXTURE", 1, 0), "Checkpoint changes a legitimate supply receipt before writing")
		if not await _wait_checkpoint_ready("run_save:%d" % sample): return
		await _measure("run_save", sample, "RUN_SAVE", func() -> bool: return screen.save_checkpoint())
		var before: Dictionary = Snapshot.capture_controller(screen)
		await _release_scene()
		await _measure("scene_reopen", sample, "SCENE_LOAD", func() -> void: screen = _fresh())
		await _measure("run_restore_map", sample, "RUN_RESTORE", func() -> bool: return screen.continue_saved_run())
		check(Snapshot.capture_controller(screen) == before, "Map restore preserves the complete business snapshot")
	await _enter_battle_measured(0)
	check(is_instance_valid(screen.battle) and screen.battle.animation_settings.skip_animations == skip_presentation, "Measured Battle uses the requested presentation setting")
	if not await _wait_checkpoint_ready("initial_battle_save"): return
	var battle_saved: bool = screen.save_checkpoint()
	check(battle_saved, "Actual Battle stable point saves before repeated restoration: " + screen.save_error)
	if not battle_saved: await _abort_probe(); return
	for sample: int in sample_count:
		var before: Dictionary = Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle))
		await _release_scene()
		await _measure("scene_reopen_battle", sample, "SCENE_LOAD", func() -> void: screen = _fresh())
		await _measure("run_restore_battle", sample, "BATTLE_RESTORE", func() -> bool: return screen.continue_saved_run())
		check(Snapshot.capture_controller(screen, BattleSnapshot.capture(screen.battle)) == before, "Battle restoration preserves state and both RNG streams")
		await _measure("confirmation_open", sample, "BATTLE_CONFIRMATION", func() -> void: screen.open_save_menu())
		await _measure("confirmation_close", sample, "BATTLE_CONFIRMATION", func() -> void: screen.save_menu.hide())


func _measure_flow() -> void:
	for sample: int in sample_count:
		await _profile("flow-%02d" % sample)
		await _measure("run_start", sample, "CAMPAIGN_MAP", func() -> bool: return screen.start_run(4242, screen.setup_ui.get_members()), "new_profile")
		await _enter_battle_measured(sample)
		await _measure("confirmation_open", sample, "BATTLE_CONFIRMATION", func() -> void: screen.open_save_menu())
		await _measure("confirmation_close", sample, "BATTLE_CONFIRMATION", func() -> void: screen.save_menu.hide())
		await _measure("abandon_request", sample, "BATTLE_CONFIRMATION", func() -> bool: return screen.request_abandon())
		await _measure("battle_exit_to_summary", sample, "RUN_SUMMARY", func() -> bool: return screen.confirm_abandon())
		check(screen.run_state.run_outcome == "ABANDONED" and screen.run_store.inspect().status == "CLOSED", "Actual abandon completes permanent archives and closes the Run")
		await _measure("summary_reopen", sample, "RUN_SUMMARY", func() -> void: screen._show_summary())
		await _measure("summary_return_setup", sample, "SCENE_TRANSITION", func() -> bool: return screen.restart_same_seed())


func _measure_lifecycle() -> void:
	await _profile("lifecycle")
	_expand_roster()
	var start_monitors: Dictionary = Probe.monitors()
	for sample: int in stress_iterations:
		await _measure("stress_kennel_open", sample, "KENNEL", func() -> void: screen.open_kennel())
		await _measure("stress_kennel_close", sample, "KENNEL", func() -> void: screen.kennel_ui.close())
	var after_kennel: Dictionary = Probe.monitors()
	for sample: int in stress_iterations:
		await _measure("stress_build_open", sample, "BUILD", func() -> void: screen.open_build_editor())
		await _measure("stress_build_close", sample, "BUILD", func() -> void: screen.build_editor.close())
	var after_build: Dictionary = Probe.monitors()
	check(after_kennel.nodes == start_monitors.nodes and after_build.nodes == start_monitors.nodes, "Repeated real UI presentation does not retain additional nodes")
	fixture_details["lifecycle"] = {"iterations_per_ui": stress_iterations, "before": start_monitors, "after_kennel": after_kennel, "after_build": after_build,
		"memory_scope": "Godot static allocations; retained resources and allocator caches are included; not OS resident memory"}


func _write_result() -> void:
	if not _initial_meta_info16.is_empty():
		_initial_meta_info16["source_sha256_after"] = FileAccess.get_sha256(_initial_meta_info16.source)
		check(_initial_meta_info16.source_sha256_after == _initial_meta_info16.source_sha256_before, "Matched source remains immutable through all measured work")
	var frames: Array[Dictionary] = []
	if is_instance_valid(sampler): frames = sampler.rows
	var result: Dictionary = {"passed": failures.is_empty(), "complete": false, "checks": checks, "failures": failures,
		"scope": "FORMAL_SCENES_CONTROLLED_VALIDATED_HISTORY_FIXTURES", "natural_play_samples": 0,
		"configuration": {"part": part, "samples": sample_count, "dogs": dog_count, "resolution": [requested_resolution.x, requested_resolution.y],
			"display_server": DisplayServer.get_name(), "godot": Engine.get_version_info(), "rendering_method": RenderingServer.get_current_rendering_method(),
			"animation": "skip" if skip_presentation else "normal", "headless_realtime": true, "autosave": use_autosave, "process_id": OS.get_process_id()},
		"measurement_notes": {"sync_usec": "Only the synchronous real method call; excludes the deliberate frame-settle wait",
			"end_to_end_usec": "Method call plus separately identified frame-settle wait; never treated as CPU script time",
			"frames": "Godot engine delta and monotonic wall interval are separate; monitor process time is not exclusive script time",
			"unmeasured": ["exclusive_script_cpu_usec", "os_resident_memory_bytes", "separated_filesystem_io_and_serialization_usec"],
			"viewport_render_times": "Guarded RenderingServer CPU/GPU render timers in milliseconds; unsupported/zero samples are null and remain unmeasured. They are not summed with frame wall time.",
			"cold_scope": "resource_cold is the first operation of this process, not an OS page-cache flush; scene_reopen retains process resource caches"},
		"initial_meta_fixture": _initial_meta_info16, "fixture": fixture_details, "preparation_waits": preparation_waits, "observations": observations, "frames": frames}
	if is_instance_valid(sampler): result.complete = not sampler.active
	if not report_path.is_empty(): Probe.write_json(report_path, result)

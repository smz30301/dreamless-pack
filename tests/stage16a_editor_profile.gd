extends Node

const CampaignScene = preload("res://scenes/survival_campaign.tscn")
@export var evidence_root: String = ""
var screen: Node
var frame_rows: Array = []
var operations: Array = []
var phase: String = "WAITING_FOR_PROFILER"
var recording: bool = false
var standalone_profile: bool = false
var previous_tick: int = 0


func _ready() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--profile-root="): evidence_root = argument.trim_prefix("--profile-root=")
		if argument == "--standalone-profile": standalone_profile = true
	if evidence_root.is_empty():
		push_error("Stage16A editor harness requires an explicit isolated evidence_root")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(evidence_root)
	screen = CampaignScene.instantiate()
	screen.sample_kind = "CONTROLLED_CAMPAIGN_FIXTURE"
	screen.meta_save_path = evidence_root.path_join("meta.json")
	screen.run_save_path = evidence_root.path_join("run")
	screen.autosave_enabled = true
	screen.animation_settings.skip_animations = false
	add_child(screen)
	if RenderingServer.has_method("viewport_set_measure_render_time"):
		RenderingServer.call("viewport_set_measure_render_time", get_viewport().get_viewport_rid(), true)
	_run.call_deferred()


func _process(delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	if recording:
		var row: Dictionary = {"phase": phase, "delta_usec": delta * 1000000.0,
			"wall_usec": now - previous_tick, "process_usec": Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0,
			"nodes": Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			"static_memory_bytes": Performance.get_monitor(Performance.MEMORY_STATIC),
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
		if RenderingServer.has_method("viewport_get_measured_render_time_cpu"):
			row["root_render_cpu_ms"] = RenderingServer.call("viewport_get_measured_render_time_cpu", get_viewport().get_viewport_rid())
			row["root_render_gpu_ms"] = RenderingServer.call("viewport_get_measured_render_time_gpu", get_viewport().get_viewport_rid())
		frame_rows.append(row)
	previous_tick = now


func _run() -> void:
	while not FileAccess.file_exists(evidence_root.path_join("START_PROFILE")):
		await get_tree().create_timer(0.25).timeout
	recording = true
	phase = "setup_idle"
	await _frames(120)
	for index: int in 10:
		phase = "kennel_open"
		var started: int = Time.get_ticks_usec()
		screen.open_kennel()
		operations.append({"operation": phase, "sample": index, "sync_usec": Time.get_ticks_usec() - started})
		await _frames(12)
		screen.kennel_ui.close()
		await _frames(4)
		phase = "build_open"
		started = Time.get_ticks_usec()
		screen.open_build_editor()
		operations.append({"operation": phase, "sample": index, "sync_usec": Time.get_ticks_usec() - started})
		await _frames(12)
		screen.build_editor.close()
		await _frames(4)
	phase = "campaign_start"
	var started: int = Time.get_ticks_usec()
	var started_run: bool = screen.start_run(4242, screen.setup_ui.get_members())
	operations.append({"operation": phase, "sync_usec": Time.get_ticks_usec() - started, "succeeded": started_run})
	await _frames(120)
	if started_run:
		phase = "battle_enter"
		started = Time.get_ticks_usec()
		var entered: bool = screen.select_route_node(screen.run_state.route_graph.layers[0][0])
		operations.append({"operation": phase, "sync_usec": Time.get_ticks_usec() - started, "succeeded": entered})
		await _frames(180)
		phase = "battle_idle_with_real_autosave"
		await _frames(360)
	recording = false
	phase = "PROFILE_COMPLETE"
	var result: Dictionary = {"completed": true, "mode": "MATCHED_STANDALONE_GAME" if standalone_profile else "EDITOR_LAUNCHED_GAME",
		"engine": Engine.get_version_info(), "rendering_method": RenderingServer.get_current_rendering_method(),
		"audio_driver": AudioServer.call("get_driver_name") if AudioServer.has_method("get_driver_name") else null,
		"viewport_logical": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"window_physical_pixels": [get_window().size.x, get_window().size.y],
		"history_rows_per_dog": 0, "dogs": 4, "ui_samples": 10,
		"autosave_enabled": true, "skip_animations": false, "frame_rows": frame_rows,
		"operations": operations, "natural_play_samples": 0}
	var file := FileAccess.open(evidence_root.path_join("editor_measurements.json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(result, "\t"))
		file.close()
	print("STAGE16A_EDITOR_PROFILE_COMPLETE ", evidence_root)
	if standalone_profile: get_tree().quit()


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().process_frame


func _exit_tree() -> void:
	if is_instance_valid(screen): screen.shutdown()

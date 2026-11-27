extends RefCounted


class FrameSampler extends Node:
	var rows: Array[Dictionary] = []
	var label: String = "IDLE"
	var previous_usec: int = 0
	var active: bool = true
	var measured_viewports: Dictionary = {}

	func watch_viewport(viewport: Viewport, viewport_label: String) -> void:
		if not RenderingServer.has_method("viewport_set_measure_render_time"): return
		RenderingServer.call("viewport_set_measure_render_time", viewport.get_viewport_rid(), true)
		measured_viewports[viewport_label] = weakref(viewport)

	func _render_times() -> Dictionary:
		var result: Dictionary = {}
		for viewport_label: String in measured_viewports:
			var viewport: Viewport = measured_viewports[viewport_label].get_ref()
			if viewport == null: continue
			var row: Dictionary = {"cpu_msec": null, "gpu_msec": null}
			if RenderingServer.has_method("viewport_get_measured_render_time_cpu"):
				var value: float = float(RenderingServer.call("viewport_get_measured_render_time_cpu", viewport.get_viewport_rid()))
				row.cpu_msec = value if value > 0.0 else null
			if RenderingServer.has_method("viewport_get_measured_render_time_gpu"):
				var value: float = float(RenderingServer.call("viewport_get_measured_render_time_gpu", viewport.get_viewport_rid()))
				row.gpu_msec = value if value > 0.0 else null
			result[viewport_label] = row
		return result

	func _process(delta: float) -> void:
		var now: int = Time.get_ticks_usec()
		if active:
			rows.append({"label": label, "ticks_usec": now, "engine_delta_usec": delta * 1000000.0,
				"wall_interval_usec": now - previous_usec if previous_usec > 0 else null,
				"fps_monitor": Performance.get_monitor(Performance.TIME_FPS),
				"process_time_usec": Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0,
				"physics_process_time_usec": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000000.0,
				"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
				"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
				"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
				"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
				"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
				"rendered_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
				"static_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)), "viewport_render_times": _render_times()})
		previous_usec = now


static func monitors() -> Dictionary:
	return {"ticks_usec": Time.get_ticks_usec(),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"orphan_nodes": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"static_memory_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"static_memory_max_bytes": int(Performance.get_monitor(Performance.MEMORY_STATIC_MAX)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"rendered_objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"process_time_usec": Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0}


static func write_json(path: String, data: Dictionary) -> bool:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null: return false
	file.store_string(JSON.stringify(data, "\t", false))
	file.close()
	return true

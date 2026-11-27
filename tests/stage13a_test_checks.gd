extends "res://tests/stage12a_test_checks.gd"

const PARTS13A: Array[String] = ["map", "replacement", "supply", "camp", "event", "shop", "integration", "retreat", "lifecycle"]


func _run() -> void:
	requested_part = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): requested_part = argument.trim_prefix("--part=")
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage13A evidence directory exists")
	root.size = Vector2i(1280, 800)
	var before := definitions_snapshot_12a()
	var parts: Array[String] = []
	if requested_part == "all": parts.assign(PARTS13A)
	else: parts.append(requested_part)
	var completed: Array[String] = []
	for part: String in parts:
		var path := "res://tests/stage13a_%s_checks.gd" % part
		var helper: GDScript = load(path) if ResourceLoader.exists(path) else null
		if helper != null and helper.can_instantiate():
			await helper.new().call("run", self)
			completed.append(part)
		else: check(false, "Required Stage13A part is missing or invalid: " + part)
	check(definitions_snapshot_12a() == before, "Stage13A preserves every shared formal definition")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stage13A cleanup has zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "completed_parts": completed, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", ecosystem_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

extends "res://tests/stage12a_test_checks.gd"

const PARTS12B: Array[String] = ["debug", "graph", "nodes", "deck", "cards", "traits", "rest", "ui", "integration", "observation"]
var completed_parts_12b: Array[String] = []


func _run() -> void:
	requested_part = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): requested_part = argument.trim_prefix("--part=")
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/run-stage12b/stage12b/"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage12B evidence directory available")
	root.size = Vector2i(1280, 800)
	var before := definitions_snapshot_12a()
	var parts: Array[String] = []
	if requested_part == "all": parts.assign(PARTS12B)
	else: parts.append(requested_part)
	for part: String in parts:
		var path := "res://tests/stage12b_%s_checks.gd" % part
		if not PARTS12B.has(part) or not ResourceLoader.exists(path):
			check(false, "Stage12B part missing: " + part)
			continue
		var helper: Resource = load(path).new() as Resource
		var previous := results.size()
		await helper.call("run", self)
		check(results.size() > previous, "Stage12B gate executes assertions: " + part)
		completed_parts_12b.append(part)
	check(definitions_snapshot_12a() == before, "Stage12B preserves shared definitions during runtime")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stage12B leaves zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "completed_parts": completed_parts_12b, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", ecosystem_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

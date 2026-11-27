extends "res://tests/stage12a_test_checks.gd"

const PARTS12C: Array[String] = ["foundation", "cards", "movement", "feedback", "random", "reward", "route", "integration", "lifecycle"]
var completed_parts_12c: Array[String] = []


func _run() -> void:
	requested_part = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): requested_part = argument.trim_prefix("--part=")
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/stage12c/stage12c/"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage12C evidence directory available")
	root.size = Vector2i(1280, 800)
	var before := definitions_snapshot_12a()
	var parts: Array[String] = []
	if requested_part == "all": parts.assign(PARTS12C)
	else: parts.append(requested_part)
	for part: String in parts:
		var path := "res://tests/stage12c_%s_checks.gd" % part
		if not PARTS12C.has(part) or not ResourceLoader.exists(path):
			check(false, "Stage12C required part missing: " + part)
			continue
		var helper: Resource = load(path).new() as Resource
		var previous := results.size()
		await helper.call("run", self)
		check(results.size() > previous, "Stage12C part executes assertions: " + part)
		completed_parts_12c.append(part)
	check(definitions_snapshot_12a() == before, "Stage12C preserves shared definitions at runtime")
	if is_instance_valid(run_screen):
		run_screen.shutdown()
		run_screen.free()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stage12C final cleanup leaves zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "completed_parts": completed_parts_12c, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", ecosystem_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

extends "res://tests/stage11e_test_checks.gd"

const RunCatalog12A = preload("res://run/run_catalog.gd")
const PARTS12A: Array[String] = ["data", "setup", "result", "persistence", "reward", "flow", "diagnostics"]
const HELPERS12A: Dictionary = {
	"data": preload("res://tests/stage12a_data_checks.gd"),
	"setup": preload("res://tests/stage12a_setup_checks.gd"),
	"result": preload("res://tests/stage12a_result_checks.gd"),
	"persistence": preload("res://tests/stage12a_persistence_checks.gd"),
	"reward": preload("res://tests/stage12a_reward_checks.gd"),
	"flow": preload("res://tests/stage12a_flow_checks.gd"),
	"diagnostics": preload("res://tests/stage12a_diagnostics_checks.gd"),
}
var completed_parts_12a: Array[String] = []
var run_screen: Node


func _run() -> void:
	requested_part = "all"
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--part="): requested_part = argument.trim_prefix("--part=")
	if report_dir == "res://../reports/battle-stage5/battle/": report_dir = "res://../reports/run-stage12a/stage12a/"
	check(DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(report_dir)) == OK, "Stage12A report directory is available")
	root.size = Vector2i(1280, 800)
	var before := definitions_snapshot_12a()
	if requested_part == "all":
		for part: String in PARTS12A: await run_part_12a(part)
	elif PARTS12A.has(requested_part):
		await run_part_12a(requested_part)
	else: check(false, "Unknown Stage12A part: " + requested_part)
	check(definitions_snapshot_12a() == before, "Entire Short Run verification preserves every shared definition")
	if is_instance_valid(run_screen):
		if run_screen.has_method("shutdown"): run_screen.shutdown()
		run_screen.free()
	if is_instance_valid(sandbox): sandbox.free()
	elif is_instance_valid(battle):
		battle.shutdown()
		battle.free()
	await process_frame
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Stage12A cleanup leaves zero orphan nodes")
	var mode := "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	ecosystem_observations["requested_part"] = requested_part
	ecosystem_observations["completed_parts"] = completed_parts_12a.duplicate()
	write_json_11bc("checks-" + mode + ".json", {"part": requested_part, "completed_parts": completed_parts_12a, "checks": results.size(), "failures": failures, "passed": failures == 0, "results": results})
	write_json_11bc("observations-" + mode + ".json", ecosystem_observations)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)


func run_part_12a(part: String) -> void:
	if not HELPERS12A.has(part):
		check(false, "Stage12A part not implemented yet: " + part)
		return
	var helper_script: GDScript = HELPERS12A[part] as GDScript
	var helper: Resource = helper_script.new() as Resource
	var previous := results.size()
	await helper.call("run", self)
	check(results.size() > previous, "Stage12A part executes real assertions: " + part)
	completed_parts_12a.append(part)


func definitions_snapshot_12a() -> Dictionary:
	return {"battle_definitions": definitions_snapshot_11e(), "run_routes": resource_snapshot_11e(RunCatalog12A.ROUTES)}

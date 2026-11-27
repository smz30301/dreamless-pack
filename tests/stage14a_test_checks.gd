extends "res://tests/stage13b04_test_checks.gd"

const PARTS14: Array[String] = ["campaign-data", "encounters", "elites", "boss", "chapter-flow", "ui-endings", "campaign-validation"]
var completed14: Array[String] = []
var observations14: Dictionary = {}
var gate14: int = 1


func click14(button: Button) -> void:
	await frames13b()
	if mode13b == "visual": await RenderingServer.frame_post_draw
	check(button.is_visible_in_tree() and not button.disabled, "Actual Campaign UI input targets an enabled button in its owning Godot Window")
	var window: Window = button.get_window()
	var position := button.get_global_rect().get_center()
	var receiver: Window = window
	if window != root and window.is_embedded():
		position += Vector2(window.position)
		receiver = root
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	receiver.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		receiver.push_input(event, true)
	await frames13b()


func _run() -> void:
	mode13b = "visual" if OS.get_cmdline_user_args().has("--capture") else "headless"
	sandbox_path = ProjectSettings.globalize_path(report_dir) + "isolated-" + mode13b + "-" + MetaService.new_run_token() + "/"
	check(DirAccess.make_dir_recursive_absolute(sandbox_path) == OK, "Campaign tests use isolated saves")
	root.size = Vector2i(1280, 800)
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--gate="): gate14 = argument.trim_prefix("--gate=").to_int()
	var before := definitions_snapshot_12a()
	for index: int in gate14:
		var path: String = "res://tests/stage14a_%s_checks.gd" % PARTS14[index].replace("-", "_")
		var helper: GDScript = load(path) if ResourceLoader.exists(path) else null
		if helper == null or not helper.can_instantiate():
			check(false, "Required Campaign part is missing: " + path)
			continue
		var count_before: int = results.size()
		await helper.new().run(self)
		check(results.size() > count_before, "Campaign part executes actual assertions: " + PARTS14[index])
		completed14.append(PARTS14[index])
	check(definitions_snapshot_12a() == before, "Campaign preserves formal resource definitions")
	if is_instance_valid(run_screen): run_screen.shutdown(); run_screen.free()
	await frames13b()
	check(int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Campaign leaves no orphan nodes")
	write_json_11bc("checks-" + mode13b + ".json", {"passed": failures == 0, "part": "all", "checks": results.size(), "failures": failures, "completed_parts": completed14, "results": results})
	write_json_11bc("observations-" + mode13b + ".json", observations14)
	print("RESULT: %d checks, %d failures" % [results.size(), failures])
	quit(0 if failures == 0 else 1)

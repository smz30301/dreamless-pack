extends "res://tests/core/special_mechanism_checks.gd"

var gates := OS.get_environment("DOGDUNGEON_P3_GUI")


func run() -> void:
	open_app(true, true)
	var battle := _battle(["ROCK_TAMER", "BONE_PRIEST"])
	if battle == null:
		finish()
		return
	_position(battle, [[3, 3], [2, 3], [4, 3], [5, 2]])
	_turn(battle, 1)
	app.battle_view.refresh()
	app.battle_view._select_skill(0)
	app.battle_view._target(Catalog.axial([5, 3]))
	check(battle.actors[5].is_alive(), "HUD 技能选择和棋格输入实际召来骨犬")
	await _gate("01-companion-hud")

	var start := Adventure.create(2235, [Special.member("CARTER"), Special.member("ASH_FIRE")], {}, {}, true)
	start = Adventure.apply(start, "starting", {"id": "R06"}).payload
	_show(start)
	await _gate("02-carter-route")
	_click("卡特免费重选")
	var data: Dictionary = Save.read().payload
	check(data.run.demo.p3.rerolls.get("1") == 1, "卡特按钮实际提交重选结果")
	var route := Route.current(data.run.demo)
	data.run.demo.active = Route.first_kind(route, "event")
	data.run.status = "event"
	Economy.change(data, "echoes", "fixture", "fixture", "test", 30)
	_show(data)
	await _gate("03-recruitment")
	for control: Node in app.screen.find_children("*", "CheckButton", true, false):
		if control.visible and control.text.contains("失踪"):
			control.button_pressed = true
			break
	_click("确认 招募")
	data = Save.read().payload
	check(data.run.status == "route" and data.run.demo.event_receipts.size() == 1, "招募按钮实际记录新队员")
	data.run.demo.active = Route.first_kind(route, "camp")
	data.run.status = "camp"
	_show(data)
	await _gate("04-specialize")
	var role := Special.role(data.departure[0].id)
	_click(Special.roster().roles[role].growth[0])
	check(Save.read().payload.run.demo.p3.growth.get(data.departure[0].id) == 1, "营地专精按钮实际保存强化")
	finish()


func _show(data: Dictionary) -> void:
	check(Save.commit(data) == OK, "测试检查点写入隔离档")
	app.show_home()
	app._resume()


func _click(prefix: String) -> void:
	for node: Node in app.screen.find_children("*", "Button", true, false):
		if node.text.begins_with(prefix) and node.visible and not node.disabled:
			node.pressed.emit()
			return
	check(false, "没有可操作按钮 " + prefix)


func _gate(point: String) -> void:
	if gates.is_empty():
		return
	await RenderingServer.frame_post_draw
	print("P3_SCREEN ", point)
	var deadline := Time.get_ticks_msec() + 90000
	while not FileAccess.file_exists(gates.path_join("go-" + point)) and Time.get_ticks_msec() < deadline:
		await process_frame

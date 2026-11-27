extends "res://tests/core/ecology_mechanism_checks.gd"

var gates := OS.get_environment("DOGDUNGEON_P4_GUI")


func run() -> void:
	open_app(true, true, true)
	_catalog()
	var story: Dictionary = proposals.ecology_07
	var data := Adventure.create(int(story.seed), members, {}, {}, true, true)
	data = Adventure.apply(data, "starting", {"id": "R08"}).payload
	data.run.demo.chapter = story.chapter
	var route := Route.current(data.run.demo)
	var target: Dictionary = route.nodes[story.node]
	for previous: Dictionary in route.nodes.values():
		if target.id in previous.next:
			data.run.demo.current = previous.id
			data.run.demo.completed[previous.id] = true
			break
	check(Save.commit(data) == OK, "正式路线前置进度保存于隔离档")
	app._resume()
	for control: Node in app.screen.find_children("*", "Control", true, false):
		var script: Script = control.get_script()
		if script != null and script.resource_path.ends_with("core_route_canvas.gd"):
			control.buttons[target.id].pressed.emit()
			break
	var ready: Button
	for button: Node in app.screen.find_children("*", "Button", true, false):
		if button.text.begins_with("进入") and not button.disabled:
			ready = button
			break
	check(ready != null, "正式预览页提供可进入的生态阵型")
	await _gate("01-ecology-route")
	if ready == null:
		finish()
		return
	ready.pressed.emit()
	var battle := app.battle_view.battle
	check(battle.arena.config.id == "ecology_07", "图形预览按原按钮进入显示的阵容")
	arrange(battle)
	battle.arena.state.plans.clear()
	for enemy: Unit in battle.enemy_units:
		var plan: Dictionary = battle.arena._prepare(enemy)
		if not plan.is_empty():
			battle.arena.state.plans[String(enemy.name)] = plan
	app.battle_view.refresh()
	check(not battle.arena.warning_cells().is_empty(), "敌方范围预警进入真实棋盘覆盖层")
	await _gate("02-ecology-intent")

	battle = open_formation("ecology_17")
	arrange(battle)
	var wiring := battle.enemy_units[0]
	var wire_plan: Dictionary = battle.arena._prepare(wiring)
	battle.arena.state.plans[String(wiring.name)] = wire_plan
	battle.arena.end_player(battle.player_units[0])
	battle.arena.execute(wiring)
	app.battle_view.refresh()
	check(battle.arena.ecology.marks().values().has("绊"), "真实陷阱标记进入棋盘")
	await _gate("03-ecology-trap")

	battle = open_formation("ecology_furnace")
	arrange(battle)
	var boss := battle.enemy_units[0]
	boss.take_damage(ceili(boss.max_hp * 0.51))
	battle.round_number = int(battle.arena.state.transition_until) + 1
	battle.arena.state.plans.clear()
	var attack: Dictionary = battle.arena._prepare(boss)
	battle.arena.state.plans[String(boss.name)] = attack
	app.battle_view.refresh()
	check(attack.get("embers", []).size() > 0, "半血后实际显示同伴残炭预警")
	await _gate("04-ecology-boss")
	finish()


func _gate(label: String) -> void:
	if gates.is_empty():
		return
	await RenderingServer.frame_post_draw
	print("P4_SCREEN ", label)
	var deadline := Time.get_ticks_msec() + 90000
	while not FileAccess.file_exists(gates.path_join("go-" + label)) and Time.get_ticks_msec() < deadline:
		await process_frame

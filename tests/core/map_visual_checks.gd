extends "res://tests/core/map_fixture.gd"

var gates := OS.get_environment("DOGDUNGEON_P5_GUI")


func run() -> void:
	open_app(true, true, true, true)
	catalog()
	root.size = Vector2i(1280, 800)
	await process_frame
	for index in range(1, 9):
		var key := "M%02d:0" % index
		var selected: Array = PAIRS[3] if index in [5, 7, 8] else []
		var battle := open_map(key, selected)
		check(battle != null, key + " 原生窗口打开实际战斗")
		if battle == null:
			continue
		var view := app.battle_view
		var actor := battle.active()
		if actor != null:
			view.board.cursor = actor.hex_coordinate
		view.refresh()
		check(view.objective_label.visible and view.board.grid.cells.size() < view.board.grid.columns * view.board.grid.rows,
			key + " 原生窗口显示真实裁边和目标")
		await _gate("M%02d-main" % index)
		if index == 5:
			root.size = Vector2i(1024, 700)
			await process_frame
			var thunder := battle.player_units[1]
			place(battle, thunder, Maps.point([6, 1]))
			place(battle, battle.enemy_units[0], Maps.point([8, 1]))
			activate(battle, thunder)
			view.refresh()
			view.skill_buttons[1].pressed.emit()
			check(view.board.selected_slot == 1 and view.board.size.x > 375, "小窗口展示高低差和技能范围")
			await _gate("M05-compact-skill")
			root.size = Vector2i(1280, 800)
		if index == 7:
			root.size = Vector2i(1440, 900)
			battle.round_number += 1
			battle._build_order()
			battle._seek_player()
			view.refresh()
			check(view.objective_label.text.contains("南桥") and battle.grid.submerged.has(Maps.point([3, 2])),
				"宽窗口显示下轮真实换潮")
			await _gate("M07-south-tide")
			root.size = Vector2i(1280, 800)
	finish()


func _gate(label: String) -> void:
	if gates.is_empty():
		return
	await process_frame
	await RenderingServer.frame_post_draw
	print("P5_SCREEN ", label)
	var deadline := Time.get_ticks_msec() + 120000
	while not FileAccess.file_exists(gates.path_join("go-" + label)) and Time.get_ticks_msec() < deadline:
		await process_frame

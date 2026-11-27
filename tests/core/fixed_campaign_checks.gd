extends "res://tests/core/core_fixture.gd"

const Catalog = preload("res://run/core_demo_catalog.gd")
const Route = preload("res://run/core_route.gd")
const Adventure = preload("res://run/core_adventure.gd")
const Driver = preload("res://tests/core/demo_combat_driver.gd")
const LayoutValidator = preload("res://battlefields/battlefield_layout_validator.gd")
const SEED := 2235
const KITS := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]
var captures := OS.get_environment("DOGDUNGEON_FIXED_CAPTURES")


func run() -> void:
	open_app(true, true, true, true)
	if not app.load_error.is_empty():
		finish()
		return
	var departure := Controller.Setup.Departure.new()
	departure.p3_enabled = true
	check(departure.open().is_empty(), "开启正式犬舍")
	var ids := departure.eligible_ids().slice(0, 2)
	var members: Array = departure.build_members(ids, KITS).get("members", [])
	if members.size() != 2:
		check(false, "两名标准犬只和技能组可出战")
		finish()
		return
	var initial := Adventure.create(SEED, members, {}, {}, true, true, true)
	var result := Adventure.apply(initial, "starting", {"id": "R08"})
	check(result.error.is_empty(), "实际起始遗物确认")
	if not result.error.is_empty():
		finish()
		return
	initial = result.payload
	var route_preview := initial.duplicate(true)
	route_preview.run.demo.chapter = 3
	app._show_adventure(route_preview)
	await process_frame
	await _capture("chapter-3-route")
	await _legacy(initial)
	for id: String in Catalog.fixed_arenas():
		await _check_map(initial, id)
	await _solo_boss(initial)
	finish()


func _scenario(initial: Dictionary, content_id: String, chapter: int, kind: String) -> Dictionary:
	var data := initial.duplicate(true)
	var demo: Dictionary = data.run.demo
	demo.chapter = chapter
	var route := Route.current(demo)
	var node_id: String = Route.first_kind(route, kind)
	route.nodes[node_id].content = content_id
	for row: Dictionary in route.nodes.values():
		if node_id in row.next:
			demo.current = row.id
			demo.completed[row.id] = true
			break
	return Adventure.apply(data, "enter", {"id": node_id}).get("payload", {})


func _open(data: Dictionary) -> Battle:
	if data.is_empty() or Save.commit(data) != OK:
		return null
	app.show_home()
	app._resume()
	await process_frame
	return app.battle_view.battle if is_instance_valid(app.battle_view) else null


func _check_map(initial: Dictionary, id: String) -> void:
	var spec := Catalog.encounter(id)
	var battle := await _open(_scenario(initial, id, spec.chapter, spec.kind))
	check(battle != null, id + " 经过正式入口加载")
	if battle == null:
		return
	var original := Catalog.special_definition(id)
	var grid := battle.grid
	var opponent := battle.enemy_units[0]
	check(battle.arena.config.id == id and opponent.template_id == spec.enemies[0]
		and grid.battlefield_data.cell_coordinates == original.battlefield.cell_coordinates,
		id + " 配对、原图格形和部署正确")
	check(not battle.arena.warning_cells().is_empty(), id + " 首轮显示机关预警")
	var board := app.battle_view.board
	if DisplayServer.get_name() != "headless":
		var shown := true
		for at: Vector2i in grid.cells:
			var screen_point := grid.position + board.surface(at) * grid.scale
			shown = shown and Rect2(Vector2.ZERO, board.size).has_point(screen_point)
		var player := battle.player_units[0]
		var center := grid.position + board.surface(player.hex_coordinate) * grid.scale
		check(shown and board._target_at(center) == player.hex_coordinate, id + " 全图可见且点击落点一致")
	await _capture(id)
	for step in 8:
		if battle.round_number >= 2 or not battle.outcome.is_empty():
			break
		battle.end_turn()
	var mechanism := battle.arena.fixed_mechanism
	var walking := {}
	for at: Vector2i in grid.cells:
		if grid.cells[at].walkable and grid.get_object_at(at) == null:
			walking[at] = true
	check(mechanism.state.resolutions == 1 and LayoutValidator.distances(
		walking, battle.player_units[0].hex_coordinate).size() == walking.size(),
		id + " 机关触发且棋盘通路仍连通")
	var before := battle.snapshot()
	var saved := Save.read()
	check(saved.error.is_empty() and saved.payload.get("arena", {}).get("fixed_map") == before.arena.fixed_map,
		id + " 机关阶段和地形写入存档")
	app.show_home()
	app._resume()
	await process_frame
	check(is_instance_valid(app.battle_view) and app.battle_view.battle.snapshot() == before,
		id + " 战中继续复原机关、单位与意图")


func _legacy(initial: Dictionary) -> void:
	var legacy := legacy_routes(initial.duplicate(true))
	var battle := await _open(_scenario(legacy, "furnace_boss", 2, "boss"))
	check(battle != null and battle.grid.battlefield_data.battlefield_id == "M08", "两章旧格式读档保留原首领地图")
	if battle != null:
		var before := battle.snapshot()
		app.show_home()
		app._resume()
		await process_frame
		check(is_instance_valid(app.battle_view) and app.battle_view.battle.snapshot() == before,
			"旧格式仍可恢复正在进行的首领战")
	legacy.run.demo.chapter = 2
	var boundary_id := Route.first_kind(Route.current(legacy.run.demo), "boundary")
	legacy.run.demo.active = boundary_id
	legacy.run.status = "boundary"
	var end := Adventure.apply(legacy, "extract")
	check(Route.final_chapter(legacy.run.demo) and end.error.is_empty() and end.payload.run.demo.final.outcome == "victory",
		"旧格式第二章末仍可通关结算")


func _solo_boss(initial: Dictionary) -> void:
	var data := _scenario(initial, "brain_chamber_circuit", 3, "boss")
	data.units[0].hp = 0
	var battle := await _open(data)
	check(battle != null, "第三章单犬进入恐惧低语者战斗")
	if battle == null:
		return
	var advanced := false
	for turn in 150:
		if not battle.outcome.is_empty():
			break
		if not advanced and battle.arena.state.phase == 2 and not battle.arena.state.plans.is_empty():
			advanced = true
			await _capture("dread-phase-2")
		Driver.turn(battle)
	check(advanced and battle.outcome == "victory", "单犬通过实际技能、移动和结束回合击败两阶段首领")
	await process_frame
	await process_frame
	var saved := Save.read()
	check(saved.error.is_empty() and saved.payload.get("settlement", {}).get("result", {}).get("map_id") == "brain_chamber_circuit",
		"第三章首领进入正式战后结算")
	await _capture("dread-settlement")
	if saved.error.is_empty() and is_instance_valid(app.settlement_view):
		app.settlement_view.action_requested.emit("rewards", {})
		var offered: Array = Save.read().payload.settlement.rewards
		var relic: Dictionary = offered.filter(func(row: Dictionary) -> bool: return row.kind == "relic")[0]
		var choice := app.settlement_view.relic_choice
		check(choice != null and relic.options.has("R12"), "第三章首领先弹出含冷井石的二选一")
		await _capture("dread-relic-choice")
		app.show_home()
		app._resume()
		check(app.settlement_view.relic_choice != null and Save.read().payload.settlement.rewards == offered,
			"遗物二选一读档后仍为同一组选项")
		choice = app.settlement_view.relic_choice
		(choice.find_child("R12", true, false) as Button).pressed.emit()
		check(app.settlement_view.relic_choice == choice and choice.find_children("*", "Button", true, false).size() >= 2,
			"点冷井石进入存活队员绑定")
		await _capture("dread-relic-binding")
		(choice.find_children("*", "Button", true, false)[0] as Button).pressed.emit()
		var after_binding: Dictionary = Save.read().payload
		check(app.settlement_view.relic_choice == null and after_binding.run.demo.relics.any(
			func(row: Dictionary) -> bool: return row.id == "R12" and not String(row.owner).is_empty()),
			"绑定冷井石后成功落盘并返回奖励列表")
		for reward: Dictionary in after_binding.settlement.rewards:
			if reward.state != "pending":
				continue
			var action := "claim" if reward.kind == "echoes" else "discard"
			app.settlement_view.action_requested.emit(action, {"id": reward.id})
		app.settlement_view.action_requested.emit("adventure", {})
	var after := Save.read()
	if after.error.is_empty() and after.payload.get("run", {}).get("status", "") == "route":
		var next := Route.reachable(after.payload.run.demo)
		app.adventure_view.action_requested.emit("enter", {"id": next[0]})
		await _capture("chapter-3-boundary")
		app.adventure_view.action_requested.emit("extract", {})
		check(Save.read().payload.run.demo.final.get("outcome") == "victory", "第三章通过正式章末界面确认通关")
		await _capture("chapter-3-victory")
	else:
		check(false, "第三章完成战后结算后回到路线")


func _capture(id: String) -> void:
	if captures.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(captures.path_join(id + ".png")) == OK, id + " 实机截图")

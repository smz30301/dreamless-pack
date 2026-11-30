extends "res://tests/core/core_fixture.gd"

const Catalog = preload("res://run/core_demo_catalog.gd")
const Route = preload("res://run/core_route.gd")
const Adventure = preload("res://run/core_adventure.gd")
const Shop = preload("res://run/core_shop.gd")
const Relics = preload("res://run/core_relics.gd")
const Progression = preload("res://run/core_progression.gd")
const Canvas = preload("res://run/core_route_canvas.gd")
const Driver = preload("res://tests/core/demo_combat_driver.gd")
const KITS := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]
const SEED := 2235

var checkpoint_dir := OS.get_environment("DOGDUNGEON_P2_CHECKPOINT_DIR")
var battle_metrics: Array[Dictionary] = []
var observed := {}
var run_seed := SEED
var alternate := false


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var all_features := "features" in args
	open_app(true, all_features, all_features, all_features)
	match args[0] if not args.is_empty() else "smoke":
		"smoke": await _smoke()
		"full": await _full()
		"warm": await _warm_replay()
		"alternate":
			run_seed = 9087
			alternate = true
			await _full()
		"defeat": await _defeat()
		"resume": await _restore_checkpoint(args[1])
		"retreat": await _retreat()
		"legacy": await _legacy_route(args[1])
		_: check(false, "未知 Demo 验收方式")
	finish()


func _opening() -> void:
	_press("新游戏")
	var setup := app.setup_ui
	var ids := setup.departure.eligible_ids()
	var second: String = ids[1]
	for id: String in ids:
		if setup.departure.kennel.persistent_dogs[id].breed_template_id != setup.departure.kennel.persistent_dogs[ids[0]].breed_template_id:
			second = id
			break
	_choose(setup, "Dog1", ids[0])
	_choose(setup, "Dog2", second)
	var four := "four" in OS.get_cmdline_user_args()
	if four:
		var remaining := ids.filter(func(id: String) -> bool: return id not in [ids[0], second])
		_choose(setup, "Dog3", remaining[0])
		_choose(setup, "Dog4", remaining[1])
	setup.next_button.pressed.emit()
	var kits := [["", "", ""], ["", "mend", ""]] if "sparse" in OS.get_cmdline_user_args() else KITS
	for index in 2:
		for slot in 3:
			_choose(setup, "Skill%d_%d" % [index + 1, slot + 1], kits[index][slot])
	setup.next_button.pressed.emit()
	setup.seed_input.text = str(run_seed)
	setup.seed_input.text_changed.emit(str(run_seed))
	setup.next_button.pressed.emit()
	check(setup.page == Controller.Setup.Page.CONFIRM and not setup.next_button.disabled, "选队、每犬三槽配装和固定 Seed")
	setup.next_button.pressed.emit()
	var data := _data()
	check(data.get("run", {}).get("status") == "starting"
		and data.run.demo.routes.size() == 3, "正式开局先选择遗物并写入三章")
	if data.is_empty():
		return
	check(data.departure.size() == (4 if four else 2), "存档保留全部参战席位")
	check(data.departure[0].skills == kits[0] and data.departure[1].skills == kits[1], "实际开局技能和空槽进入统一存档")
	var chooser := app.adventure_view.relic_choice
	var first := chooser.find_child("R06", true, false) as Button
	var second_choice := chooser.find_child("R08", true, false) as Button
	check(first != null and second_choice != null and first.text.is_empty() and second_choice.text.is_empty()
		and not first.tooltip_text.is_empty() and not second_choice.tooltip_text.is_empty(), "开局居中遗物二选一只显示图标与悬停说明")
	await process_frame
	await _capture_route("relic-start")
	first.pressed.emit()
	check(_data().run.status == "route", "确认起始遗物后进入路线")
	_checkpoint("route")


func _smoke() -> void:
	await _opening()
	var data := _data()
	if data.is_empty():
		return
	var first_route: Dictionary = Route.current(data.run.demo)
	check(Route.graph_valid(first_route), "第一章所有分支可抵达章末")
	var spread := Route.difficulty(first_route)
	check(first_route.paths.size() >= 4 and spread.count == first_route.paths.size()
		and spread.min >= -5 and spread.max <= 5, "路线按节点权重收敛到 0 附近")
	check(Route.generate(SEED, 1) == Route.generate(SEED, 1)
		and Shop.generate(SEED, "1-4-1", data.run.profile) == Shop.generate(SEED, "1-4-1", data.run.profile),
		"同 Seed 路线和各节点商品候选完整一致")
	check(Route.generate(SEED, 1) != Route.generate(9087, 1), "两个固定 Seed 产生不同路线内容")
	await _select_last_entry(data)
	app.adventure_view.node_cta.pressed.emit()
	await process_frame
	check(is_instance_valid(app.battle_view), "可达节点进入实际战斗")
	if not is_instance_valid(app.battle_view):
		return
	var battle := app.battle_view.battle
	var expected := battle.snapshot()
	var first_room := Adventure.node(_data())
	var expected_map: String = Route.battle_encounter(first_room).map
	check(battle.arena != null and battle.grid.battlefield_data.battlefield_id == expected_map, "加载节点真正的地图与敌人")
	check(app.battle_view.queue_label.text.begins_with("冒险 Seed %d" % SEED), "战斗 HUD 显示路线相同的冒险 Seed")
	check(_data().run.status == "battle", "实际战场与行动队列写入独立核心档")
	app.show_home()
	_press("继续核心战役")
	await process_frame
	check(is_instance_valid(app.battle_view) and app.battle_view.battle.snapshot() == expected,
		"恢复地图危险区、行动和锁定意图")


func _select_last_entry(data: Dictionary) -> void:
	for frame in 3:
		await process_frame
	var reach := Route.reachable(data.run.demo)
	var canvas := app.adventure_view.find_children("*", "", true, false).filter(
		func(view: Node) -> bool: return view is Canvas)[0] as Canvas
	var scroll := canvas.get_parent() as ScrollContainer
	var symbols := canvas.nodes
	check(reach.size() == 6 and reach.all(func(id: String) -> bool: return symbols[id].status == "reachable"),
		"六个第 1 层入口可选")
	var columns := {}
	var aligned := true
	for id: String in symbols:
		var col: int = canvas.graph.nodes[id].col
		var x: float = symbols[id].position.x
		if columns.has(col) and x != columns[col]:
			aligned = false
		columns[col] = x
	check(aligned and columns.size() == 7, "同列节点对齐，七列使用固定横坐标")
	var top: Control = symbols[canvas.graph.columns.back()[0]]
	var bottom: Control = symbols[reach[0]]
	check(bottom.position.y > top.position.y and scroll.get_global_rect().has_point(bottom.get_global_rect().get_center()),
		"入口在最下方且初次打开处于可见区域")
	check(not scroll.get_h_scroll_bar().visible and scroll.size.x > 0.92 * app.adventure_view.size.x,
		"路线居中占满页面且无需横向滚动")
	check(symbols.values().all(func(node: Control) -> bool: return node.tooltip_text == Route.NAMES[node.kind])
		and app.adventure_view.node_cta.text == "进入普通战斗",
		"所有路线提示只显示房型，入口按钮无实际战场名称")
	await _capture_route("entries")
	var last: String = reach.back()
	var node_button: Control = symbols[last]
	check(scroll.get_global_rect().has_point(node_button.get_global_rect().get_center()),
		"最右入口无需横向滚动即可点击")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	node_button._gui_input(click)
	check(app.adventure_view.node_cta_id == last and symbols[last].selected, "点击最右入口只选中节点")
	canvas.select(canvas.graph.columns.back()[0])
	check(app.adventure_view.node_cta_id == last, "不可达节点不改变当前选择")
	await _capture_route("entries-right")


func _capture_route(name: String) -> void:
	var folder := OS.get_environment("DOGDUNGEON_ROUTE_CAPTURE_DIR")
	if folder.is_empty() or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(folder.path_join(name + ".png")) == OK, "路线截图 " + name)


func _legacy_route(source: String) -> void:
	var raw := FileAccess.get_file_as_string(source)
	check(not raw.is_empty(), "取得更新前的独立 v3 存档")
	if raw.is_empty():
		return
	var file := FileAccess.open(Save.PATH, FileAccess.WRITE)
	file.store_string(raw)
	file.close()
	var loaded := Save.read()
	if not String(loaded.error).is_empty():
		check(false, loaded.error)
		return
	var data := legacy_routes(loaded.payload)
	var original: Dictionary = data.run.demo.routes.duplicate(true)
	check(original.size() == 2 and original.values().all(func(graph: Dictionary) -> bool:
		return graph.version == 3 and Route.graph_valid(graph)), "两章 v3 路线通过旧版校验")
	check(Save.commit(data, loaded.revision) == OK, "隔离档切换为两章节范围")
	app.show_home()
	_press("继续核心战役")
	await process_frame
	var resumed := _data()
	check(resumed.run.demo.routes == original and Route.reachable(resumed.run.demo) == [original["1"].first],
		"读档保留原 v3 节点、连线、内容、种子和单入口")
	var battle_entry: String = original["1"].first
	_enter(battle_entry)
	await process_frame
	check(is_instance_valid(app.battle_view) and Adventure.node(_data()).id == battle_entry, "v3 路线可进入原战斗")
	var snapshot := Save.read()
	var demo: Dictionary = data.run.demo
	demo.chapter = 2
	demo.current = Route.first_kind(original["2"], "boss")
	demo.active = Route.first_kind(original["2"], "boundary")
	data.run.status = "boundary"
	check(Save.commit(data, snapshot.revision) == OK, "恢复到旧两章存档的章末")
	app.show_home()
	_press("继续核心战役")
	_adventure("extract", {})
	var ended := _data()
	check(ended.run.demo.final.outcome == "victory" and ended.run.demo.routes == original,
		"两章旧档在第二章收束并保持原图")


func _full(start_new: bool = true) -> void:
	if start_new:
		await _opening()
	for step in 220:
		var data := _data()
		if data.is_empty() or data.run.status == "ended":
			break
		if data.run.status == "battle":
			await _fight(data)
		elif data.run.status == "settlement":
			_settle(data)
		elif data.run.status == "failed":
			print("RUN FAILED ", data.run.demo.active, " ", data.settlement.result.players)
			check(false, "完整冒险中队伍失败")
			return
		elif not _room(data):
			check(false, "未知冒险位置 " + String(data.run.status))
			return
		await process_frame
		var next := _data()
		if next.get("run", {}).get("status") == "chest":
			await _open_chest(next)
	var end := _data()
	if not end.is_empty() and end.run.status != "ended":
		print("RUN STOPPED status=%s chapter=%s active=%s content=%s feedback=%s" % [
			end.run.status, end.run.demo.chapter, end.run.demo.active,
			Adventure.node(end).get("content", ""), app.adventure_view.feedback.text if is_instance_valid(app.adventure_view) else ""])
	check(not end.is_empty() and end.run.status == "ended" and end.run.demo.final.outcome == "victory", "三个首领后正式通关结算")
	if end.is_empty() or end.run.status != "ended":
		return
	var battles: int = end.run.demo.battles.size()
	check(battles >= 21 and battles <= 38, "长地图连续完成 21–38 场实际胜利（含固定精英与事件遭遇）")
	check(end.run.demo.bosses == ["clock_boss", "furnace_boss", "dread_boss"], "连续通关并记录三次首领")
	check(end.run.profile.memory >= 70 and end.run.echoes == 0 and end.run.profile.history.size() == 1, "通关及首杀记忆入账，残响清零")
	check(end.run.demo.event_receipts.size() >= 9, "三章至少确认九个真实事件节点")
	check(end.run.demo.ledger.values().filter(func(row: Dictionary) -> bool: return row.source == "宝箱").size() == 3,
		"三章各记一笔宝箱残响")
	check(end.run.demo.camp_receipts.size() >= 1, "路线营地实际承担一次休整")
	check(observed.get("purchase", 0) >= 2, "完成两笔实际商店交易")
	check(end.run.demo.relics.size() >= 5, "起始、精英、首领的遗物均进入持有记录")
	check(end.run.profile.dogs.values().filter(func(row: Dictionary) -> bool: return row.life == "ALIVE").all(
		func(row: Dictionary) -> bool: return int(row.rest) == 1), "通关后存活犬需要局间休整")
	check(battle_metrics.size() == battles and battle_metrics.all(func(row: Dictionary) -> bool: return row.orphans == 0),
		"每场场景释放后没有孤儿节点")
	print("P2_METRICS ", JSON.stringify(battle_metrics))
	_checkpoint("final")
	var capture := OS.get_environment("DOGDUNGEON_FULL_VICTORY")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		check(image != null and image.save_png(capture) == OK, "三章完整通关实机截图")


func _open_chest(before: Dictionary) -> void:
	var demo: Dictionary = before.run.demo
	var id: String = demo.active
	var amount: int = Adventure.node(before).reward
	await _capture_route("chest-%d" % demo.chapter)
	app.show_home()
	_press("继续核心战役")
	await process_frame
	check(_data().run.demo.active == id and _data().run.echoes == before.run.echoes, "未开启宝箱读档仍待领取")
	_press("开启宝箱")
	var after := _data()
	var receipt := "%s/chest/%s" % [before.run.id, id]
	check(after.run.status == "route" and after.run.echoes == before.run.echoes + amount
		and after.run.demo.completed.has(id) and after.run.demo.ledger.get(receipt, {}).get("amount") == amount,
		"宝箱领取、路线前进和残响账本一并保存")
	app.show_home()
	_press("继续核心战役")
	await process_frame
	var reloaded := _data()
	check(reloaded.run.echoes == after.run.echoes and reloaded.run.demo.ledger == after.run.demo.ledger
		and not Adventure.apply(reloaded, "chest").error.is_empty()
		and not Adventure.apply(reloaded, "enter", {"id": id}).error.is_empty(),
		"领取后续档和重复操作都不会再发残响")


func _warm_replay() -> void:
	await _opening()
	var initial := _data()
	if initial.get("run", {}).get("status") != "route":
		return
	await _full(false)
	if failed > 0:
		return
	var saved := Save.read()
	var restored := Save.commit(initial, saved.revision) == OK
	check(restored, "隔离测试档恢复同一初始路线用于同进程对照")
	if not restored:
		return
	battle_metrics.clear()
	observed.clear()
	app.show_home()
	_press("继续核心战役")
	await process_frame
	await _full(false)


func _room(data: Dictionary) -> bool:
	var demo: Dictionary = data.run.demo
	match data.run.status:
		"route":
			var next := Route.reachable(demo)
			if next.is_empty():
				return false
			var id: String = next[0]
			for candidate: String in next:
				var node: Dictionary = Route.current(demo).nodes[candidate]
				var preference := ["needle_hall", "needle_web", "relay", "relay_nest", "E01", "E04"] if alternate else [
					"script_gate", "script_lurkers", "flood", "flood_reflection", "E03", "E05"]
				if node.content in preference:
					id = candidate
					break
			_enter(id)
		"event":
			_checkpoint("event-view%d" % demo.chapter)
			var id: String = Adventure.node(data).content
			var selected := 1
			var active_view := app.adventure_view
			_adventure("event", {"choice": selected, "target": _living(data), "confirmed": true})
			if active_view == app.adventure_view:
				if id == "E03":
					_adventure("event", {"choice": selected, "target": 1, "confirmed": true})
				if active_view == app.adventure_view:
					_adventure("event", {"choice": -1})
			_checkpoint("event%d" % demo.chapter)
		"shop":
			var affordable: bool = data.run.echoes >= Shop.price(data, "S01") and int(demo.shops[demo.active].stock.get("S01", 0)) > 0
			if affordable:
				_adventure("buy", {"id": "S01"})
				var changed := _data()
				check(changed.run.demo.shops[demo.active].stock.S01 == 0 and changed.run.echoes == data.run.echoes - Shop.price(data, "S01"),
					"商店扣残响并保存库存")
				observed["purchase"] = int(observed.get("purchase", 0)) + 1
				if changed.run.echoes >= Shop.price(changed, "S02"):
					_adventure("buy", {"id": "S02", "target": _living(changed, true)})
			_checkpoint("shop%d" % demo.chapter)
			_adventure("leave", {})
		"camp":
			_checkpoint("camp-view%d" % demo.chapter)
			var target := _living(data, true)
			var current_view := app.adventure_view
			_adventure("camp", {"choice": "bandage", "target": target})
			if current_view == app.adventure_view:
				_adventure("camp", {"choice": "soothe", "target": target})
			_checkpoint("camp%d" % demo.chapter)
			_adventure("leave", {})
		"boundary":
			_checkpoint("boundary%d" % demo.chapter)
			if not Route.final_chapter(demo):
				var view := app.adventure_view
				_adventure("chapter_relief", {"choice": "heal"})
				if view == app.adventure_view:
					_adventure("chapter_relief", {"choice": "calm"})
				_adventure("continue", {})
				check(_data().run.demo.chapter == demo.chapter + 1, "保留消耗品、遗物和队伍进入下一章")
			else:
				_adventure("extract", {})
		_: return false
	return true


func _fight(data: Dictionary) -> void:
	var room := Adventure.node(data)
	var content := Route.encounter_id(room)
	var view := app.battle_view
	var battle := view.battle
	var start_clock := Time.get_ticks_usec()
	var turns := 0
	if battle.arena.config.kind == "boss":
		_checkpoint("boss%d" % data.run.demo.chapter)
	elif data.run.index == 1:
		_checkpoint("battle")
	while battle.outcome.is_empty() and turns < 90:
		Driver.turn(battle)
		turns += 1
		if battle.outcome.is_empty() and turns % 6 == 0:
			await process_frame
	var outcome := battle.outcome
	var phase: int = battle.arena.state.phase
	check(outcome == "victory", "真实行动完成 " + content + "，轮次 " + str(battle.round_number))
	if outcome.is_empty():
		print("STALLED ", battle.snapshot())
	await process_frame
	await process_frame
	if outcome.is_empty():
		return
	check(not is_instance_valid(view), "终局后旧战斗节点已释放")
	if Route.entry_kind(room) == "boss":
		check(phase == 2, "首领在实战中切换到第二阶段")
	battle_metrics.append({"encounter": content, "turn_calls": turns,
		"elapsed_ms": int((Time.get_ticks_usec() - start_clock) / 1000.0),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"static_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.01)})


func _settle(data: Dictionary) -> void:
	var start_clock := Time.get_ticks_usec()
	if data.settlement.step == "result":
		_settlement("rewards")
	if int(data.run.index) == 1:
		_checkpoint("rewards")
	for reward: Dictionary in data.settlement.rewards:
		if reward.kind != "relic" or reward.state != "pending":
			continue
		var options: Array = Save.read().payload.settlement.rewards.filter(
			func(row: Dictionary) -> bool: return row.id == reward.id)[0].options
		check(options.size() == 2 and options == reward.options, "遗物两项候选在结算时持久化")
		var chooser := app.settlement_view.relic_choice
		var choice := chooser.find_child(options[0], true, false) as Button
		check(choice.text.is_empty() and choice.icon != null and choice.tooltip_text.contains(Relics.definition(options[0])[5]),
			"战后图标可点击并提供完整效果")
		choice.pressed.emit()
		if Relics.definition(options[0])[1] == "赋能":
			var buttons := chooser.find_children("*", "Button", true, false)
			(buttons[0] as Button).pressed.emit()
		check(app.settlement_view.relic_choice == null, "选完遗物打开其余奖励列表")
	for reward: Dictionary in data.settlement.rewards:
		if reward.state != "pending" or reward.kind == "relic":
			continue
		var current := _data()
		if reward.kind == "lesson":
			var node := Adventure.node(current)
			var target := _living(current)
			var options := Progression.offers(current, node.lesson, "boss", target, 2)
			if not options.is_empty():
				_settlement("claim", {"id": reward.id, "target": target, "slot": 2, "skill": options[0]})
			else:
				_settlement("discard", {"id": reward.id})
		else:
			_settlement("claim", {"id": reward.id, "replace": 8})
	var before := _data()
	_press("返回路线")
	check(_data().units == before.units and _data().backpack == before.backpack, "返回路线直接继承生命、压力和背包")
	var settled := _data()
	if settled.run.status != "route":
		print("SETTLE STUCK ", settled.get("settlement", {}).get("step", "?"), " ", settled.get("settlement", {}).get("rewards", []))
	check(settled.run.status == "route", "完整结算返回路线，收据保留")
	if not battle_metrics.is_empty():
		battle_metrics[-1]["settlement_ms"] = int((Time.get_ticks_usec() - start_clock) / 1000.0)


func _defeat() -> void:
	await _opening()
	_enter(Route.reachable(_data().run.demo)[0])
	var battle := app.battle_view.battle
	for turn in 40:
		if not battle.outcome.is_empty():
			break
		battle.end_turn()
	await process_frame
	var data := _data()
	check(data.run.status == "failed" and data.run.fallen.size() == 2 and data.settlement.rewards.is_empty(), "实际敌人导致永久死亡且无奖励")
	_settlement("complete")
	data = _data()
	check(data.run.status == "ended" and data.run.profile.memory == 0 and data.run.profile.failures == 1,
		"失败仅结算一次且没有记忆")


func _retreat() -> void:
	_press("继续核心战役")
	var data := _data()
	if data.get("run", {}).get("status") == "boundary":
		check(data.run.demo.chapter == 1, "从第一章末的跨进程存档选择撤离")
		_adventure("extract", {})
		data = _data()
		check(data.run.demo.final.outcome == "retreated" and data.run.demo.final.progress == 50
			and data.run.profile.memory >= 30, "提前撤离以 50% 和相应记忆实际结算")
	else:
		check(false, "缺少第一章撤离点快照")


func _restore_checkpoint(expected: String) -> void:
	var before := _data()
	check(before.get("run", {}).get("status") == expected, "进程退出前状态 " + expected)
	_press("继续核心战役")
	await process_frame
	check(_data() == before, "继续不会重算路线、掷值、收据或余额")
	if expected == "battle":
		check(is_instance_valid(app.battle_view) and app.battle_view.battle.snapshot().arena == before.arena,
			"复原实际棋盘机关和预警")
	elif expected == "settlement":
		check(is_instance_valid(app.settlement_view) and app.settlement_view.state.settlement == before.settlement,
			"真实奖励界面还原本场")
	else:
		check(is_instance_valid(app.adventure_view) and app.adventure_view.data == before, "实际页面还原指定节点")


func _living(data: Dictionary, wounded: bool = false) -> int:
	var target := -1
	var depth := -1
	for index in 2:
		var row: Dictionary = data.units[index]
		var missing: int = int(data.departure[index].stats.max_hp) - int(row.hp) if wounded else 0
		if row.hp > 0 and missing > depth:
			target = index
			depth = missing
	return target


func _enter(id: String) -> void:
	_adventure("enter", {"id": id})


func _adventure(action: String, args: Dictionary) -> void:
	app.adventure_view.action_requested.emit(action, args)


func _settlement(action: String, args: Dictionary = {}) -> void:
	app.settlement_view.action_requested.emit(action, args)


func _data() -> Dictionary:
	var saved := Save.read()
	if not String(saved.error).is_empty():
		check(false, saved.error)
	return saved.payload


func _checkpoint(name: String) -> void:
	if checkpoint_dir.is_empty():
		return
	var file := FileAccess.open(checkpoint_dir.path_join(name + ".json"), FileAccess.WRITE)
	if file != null:
		file.store_string(FileAccess.get_file_as_string(Save.PATH))
		file.close()


func _press(label: String) -> void:
	for node: Node in app.screen.find_children("*", "Button", true, false):
		if node.text == label and not node.disabled:
			node.pressed.emit()
			return
	check(false, "找不到可用按钮 " + label)


func _choose(setup: Control, node_name: String, value: String) -> void:
	var selector := setup.find_child(node_name, true, false) as OptionButton
	for index in selector.item_count:
		if selector.get_item_metadata(index) == value:
			selector.select(index)
			selector.item_selected.emit(index)
			return
	check(false, "找不到可选项 " + node_name)

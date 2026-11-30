extends "res://tests/core/core_fixture.gd"

const Flow = preload("res://run/core_settlement.gd")
const Loot = preload("res://run/core_loot.gd")
const Field = preload("res://battlefields/battlefield_data.gd")
const KITS := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]
const SEED := 2235


func run() -> void:
	open_app()
	var arguments := OS.get_cmdline_user_args()
	var mode: String = "defeat" if arguments.is_empty() else arguments[0]
	match mode:
		"defeat": await _defeat()
		"collectible": await _collectible()
		"result": await _win(false)
		"write-rewards": await _win(true)
		"read-rewards": await _resume_rewards()
		"read-recovery": await _resume_recovery()
		"read-recovered": await _resume_recovered()
		"read-adventure": await _resume_adventure()
		"legacy": await _legacy()
		"carry-status", "carry-lethal": await _carry_status(mode == "carry-lethal")
		_: check(false, "未知测试步骤")
	finish()


func _select_opening() -> Battle:
	_press("新游戏")
	var setup := app.setup_ui
	var eligible := setup.departure.eligible_ids()
	var selected: Array[String] = [eligible[0], eligible[1]]
	for id: String in eligible:
		if setup.departure.kennel.persistent_dogs[id].breed_template_id != setup.departure.kennel.persistent_dogs[selected[0]].breed_template_id:
			selected[1] = id
			break
	_choose(setup, "Dog1", selected[0])
	_choose(setup, "Dog2", selected[1])
	setup.next_button.pressed.emit()
	for index in 2:
		for slot in 3:
			_choose(setup, "Skill%d_%d" % [index + 1, slot + 1], KITS[index][slot])
	setup.next_button.pressed.emit()
	setup.seed_input.text = str(SEED)
	setup.seed_input.text_changed.emit(str(SEED))
	setup.next_button.pressed.emit()
	check(setup.page == Controller.Setup.Page.CONFIRM and not setup.next_button.disabled, "正常开局选两犬、六技能和 Seed，可核对")
	setup.next_button.pressed.emit()
	await process_frame
	if not is_instance_valid(app.battle_view):
		check(false, "正式开局未进入战斗")
		return null
	var battle := app.battle_view.battle
	check(battle.seed_value == SEED and battle.skill_ids(0) == KITS[0] and battle.skill_ids(1) == KITS[1], "已确认的三槽配装与 Seed 进入真实战斗")
	check(battle.departure.map(func(member: Dictionary) -> String: return member.id) == selected, "两名正式参战身份进入战斗")
	return battle


func _choose(setup: Control, node_name: String, id: String) -> void:
	var selector := setup.find_child(node_name, true, false) as OptionButton
	for index in selector.item_count:
		if selector.get_item_metadata(index) == id:
			selector.select(index)
			selector.item_selected.emit(index)
			return
	check(false, "找不到选择项 " + node_name)


func _win(open_rewards: bool) -> void:
	var battle := await _select_opening()
	if battle == null:
		return
	var results := []
	battle.finished.connect(func(result: Dictionary) -> void: results.append(result))
	var view := app.battle_view
	_play_to_win(battle, true)
	check(battle.outcome == "victory" and results.size() == 1, "合法移动、普攻和技能打出一次胜利")
	if results.is_empty():
		return
	battle.end_turn()
	battle._finish()
	check(results.size() == 1 and battle.active() == null, "终局后无活动回合或第二次结束信号")
	var result: Dictionary = results[0]
	check(result.alive.size() > 0 and result.enemies.size() == 2 and result.players.size() == 2, "独立结果含参战、存活和敌方快照")
	check(result.started_at > 0 and result.ended_at >= result.started_at and result.players[0].hp_before > 0, "实测记录开场生命和开始、结束时间")
	check(result.map_id == "M01" and result.encounter_id == "M01_core_EN01_EN02" and result.seed == SEED, "结算标识对应实际遭遇、地图与 Seed")
	check(result.used_items.get("ration") == 1 and battle.grid.get_object_at(Loot.crate_hex("M01")) == null, "实战消耗过口粮，木箱实际被击破")
	await process_frame
	var data := _load_step("result")
	if data.is_empty():
		return
	check(not is_instance_valid(view) and app.settlement_view.result.id == result.id, "终局释放战斗场景，结果界面可独立显示")
	check(data.run.id == result.run_id and data.settlement.id == result.id and data.settlement.rewards.size() == 2, "本局和本战归属正确，两个来源各一笔")
	check(data.run.echoes == 0 and data.settlement.rewards[0].state == "pending", "终局落盘时奖励保持待领")
	var saved_result := FileAccess.get_file_as_string(Save.PATH)
	app.show_home()
	_press("继续核心战役")
	check(FileAccess.get_file_as_string(Save.PATH) == saved_result, "重新打开结果页只读，不重复结算")
	if not open_rewards:
		return
	_press("查看并选择奖励")
	var first := app.settlement_view
	_press("确认领取")
	check(app.settlement_data.run.echoes == 10, "通过奖励详情确认领取 10 残响")
	var revision: String = Save.read().revision
	first.action_requested.emit("claim", {"id": data.settlement.rewards[0].id})
	check(Save.read().revision == revision and app.settlement_data.run.echoes == 10, "旧界面事件和重复点击不能再写或增发")
	_load_step("rewards")


func _play_to_win(battle: Battle, break_crate: bool) -> void:
	var view := app.battle_view
	for turn in 30:
		if not battle.outcome.is_empty():
			return
		var actor := battle.active()
		while actor.ap > 0 and battle.outcome.is_empty():
			if break_crate and battle.context.used_items.is_empty() and battle.item_reason(0, actor).is_empty():
				battle.use_item(0, actor)
				continue
			var enemy := _nearest_enemy(battle, actor)
			var target := enemy.hex_coordinate
			var crate := battle.grid.get_object_at(Loot.crate_hex("M01"))
			if break_crate and crate != null:
				target = crate.hex_coordinate
			if target == enemy.hex_coordinate and battle.skill_reason(0).is_empty() and not battle.skill_targets(0, target).is_empty():
				view._select_skill(0)
				view._target(target)
				continue
			if battle.action_reason(Battle.Action.ATTACK, target).is_empty():
				view._select_action(Battle.Action.ATTACK)
				view._target(target)
				continue
			var distances: Dictionary = battle.grid.navigation_costs(target)
			var move := actor.hex_coordinate
			for at: Vector2i in battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap):
				if int(distances.get(at, 999)) < int(distances.get(move, 999)) and battle.action_reason(Battle.Action.MOVE, at).is_empty():
					move = at
			if move == actor.hex_coordinate:
				break
			view._select_action(Battle.Action.MOVE)
			view._target(move)
			if battle.active() != actor:
				break
		if battle.outcome.is_empty() and battle.active() == actor:
			view._end_turn()


func _nearest_enemy(battle: Battle, actor: Unit) -> Unit:
	var result: Unit
	var distance := 999
	for enemy in battle.enemy_units:
		var count := battle.grid.hex_distance(actor.hex_coordinate, enemy.hex_coordinate)
		if enemy.is_alive() and count < distance:
			result = enemy
			distance = count
	return result


func _resume_rewards() -> void:
	_press("继续核心战役")
	var data := _load_step("rewards")
	if data.is_empty():
		return
	var reward: Dictionary = data.settlement.rewards[0]
	var revision: String = Save.read().revision
	check(app.settlement_view.result.id == data.settlement.id and reward.state == "claimed" and data.run.echoes == 10, "进程重启后恢复奖励页及残响收据")
	app.settlement_view.action_requested.emit("claim", {"id": reward.id})
	check(Save.read().revision == revision and app.settlement_view.notice.visible, "重启后重复请求被拒绝且文件无变化")
	check(Save.commit(data, "stale-revision") == ERR_BUSY and Save.read().revision == revision, "陈旧写入被拒绝且保留最新存档")
	_press("口粮 ×1  ·  待领取")
	_press("确认领取")
	var received: Dictionary = Save.read().payload
	var crate: Dictionary = received.settlement.rewards[1]
	check(crate.state == "claimed" and received.backpack[int(crate.slot)] == {"id": "ration", "count": 1}, "木箱物资实际入包并按来源记录")
	_press("继续冒险")
	var after := _load_step("adventure")
	check(not after.is_empty() and after.units == received.units and after.backpack == received.backpack,
		"奖励处理完直接继续，队伍状态和背包原样保留")


func _resume_recovery() -> void:
	var data := _load_step("adventure")
	if data.is_empty():
		return
	data.settlement.step = "recovery"
	data.run.status = "settlement"
	check(Save.commit(data) == OK, "写入旧版待恢复档")
	app.show_home()
	_press("继续核心战役")
	var migrated := _load_step("complete")
	check(not migrated.is_empty() and migrated.units == data.units and migrated.backpack == data.backpack
		and migrated.settlement.recovery.is_empty(), "旧版待恢复档跳过选择并保持队伍数据")
	_press("继续冒险")
	_load_step("adventure")


func _resume_recovered() -> void:
	var data := _load_step("adventure")
	if data.is_empty():
		return
	var member: Dictionary = data.settlement.result.players.filter(func(row: Dictionary) -> bool: return row.hp > 0)[0]
	var target := int(member.slot)
	data.settlement.step = "recovered"
	data.run.status = "settlement"
	data.units[target].stress = maxi(0, int(data.units[target].stress) - 15)
	data.settlement.recovery = {"choice": "soothe", "target": target, "item": "", "ap_target": target, "summary": []}
	check(Save.commit(data) == OK, "写入旧版已安抚档")
	app.show_home()
	_press("继续核心战役")
	var migrated := _load_step("complete")
	check(not migrated.is_empty() and migrated.units == data.units and migrated.settlement.recovery == data.settlement.recovery,
		"旧版已安抚档保留已确认数据与一次 AP 代价")
	_press("继续冒险")
	_load_step("adventure")


func _resume_adventure() -> void:
	_press("继续核心战役")
	var data := _load_step("adventure")
	if data.is_empty():
		return
	_press("进入下一场战斗")
	await process_frame
	check(is_instance_valid(app.battle_view), "从已保存的冒险页进入下一场真实战斗")
	if not is_instance_valid(app.battle_view):
		return
	var battle := app.battle_view.battle
	var next: Dictionary = Save.read().payload
	var target := int(data.settlement.recovery.ap_target)
	check(next.run.id == data.run.id and next.run.index == 2 and next.run.encounter.id != data.settlement.id,
		"同一 Run 的下一场拥有独立 Battle ID")
	check(next.run.last_settlement.id == data.settlement.id and next.run.echoes == 10 and next.backpack == data.backpack,
		"上一场结算收据、已领奖励和背包跨战保留")
	for index in 2:
		var unit := battle.player_units[index]
		var before_hp: int = data.units[index].hp
		var recorded: int = int(battle.context.entry_hp.get(String(unit.name), 0))
		check(recorded == before_hp, "下一场部署继承每只小狗的真实生命和死亡")
		if unit.statuses.own_turns_started == int(data.units[index].turns):
			check(unit.statuses.entries == data.units[index].statuses and unit.stress == data.units[index].stress,
				"尚未行动的队员原样继承状态和压力")
	if battle.active().stable_order != target:
		check(int(battle.context.ap_penalty) == target, "其他队员先行动时，安抚代价仍在")
		app.show_home()
		_press("继续核心战役")
		battle = app.battle_view.battle
		check(int(battle.context.ap_penalty) == target, "首回合代价在战斗中保存且可继续")
		for index in 4:
			if battle.active() == null or battle.active().stable_order == target:
				break
			battle.end_turn()
	var active := battle.active()
	check(active != null and active.stable_order == target and int(battle.context.ap_penalty) == -1,
		"安抚代价在目标首次自身回合消耗一次")
	if active != null and active.stable_order == target:
		var base := active.max_ap - int(active.statuses.has("panicked"))
		check(active.ap == base - 1, "目标首回合实际少 1 AP")
		for index in 5:
			battle.end_turn()
			if battle.active() == active or battle.active() == null:
				break
		check(not active.is_alive() or (battle.active() == active
			and active.ap == active.max_ap - int(active.statuses.has("panicked"))), "后续自身回合不再次扣安抚 AP")


func _defeat() -> void:
	var meta_path: String = Controller.Setup.Departure.META_PATH
	var original_meta := FileAccess.get_file_as_string(meta_path) if FileAccess.file_exists(meta_path) else ""
	var battle := await _select_opening()
	if battle == null:
		return
	var results := []
	battle.finished.connect(func(result: Dictionary) -> void: results.append(result))
	for turn in 40:
		if not battle.outcome.is_empty():
			break
		battle.end_turn()
	check(battle.outcome == "defeat" and results.size() == 1, "用真实敌方回合打出一次失败")
	battle.end_turn()
	battle._finish()
	check(results.size() == 1, "失败后再次结束动作不会多发事件")
	await process_frame
	var data := _load_step("result")
	if data.is_empty():
		return
	check(data.settlement.result.fallen.size() == 2 and data.run.fallen.size() == 2 and data.run.status == "failed", "两名真实普通犬永久死亡写入核心纪录")
	check(data.settlement.rewards.is_empty() and data.run.echoes == 0 and data.backpack.all(func(slot: Dictionary) -> bool: return slot.is_empty()),
		"失败不发奖励，清空本局残响和背包")
	check(Flow.apply(data, "rewards").payload.is_empty() and Flow.apply(data, "recover", {"choice": "skip"}).payload.is_empty(),
		"失败没有领奖或恢复的通道")
	if OS.get_cmdline_user_args().has("defeat"):
		return
	_press("返回主界面")
	_load_step("complete")
	_press("继续核心战役")
	check(app.settlement_view.result.outcome == "defeat", "失败存档可重新查看")
	_press("返回主界面")
	_press("新游戏")
	var departure := app.setup_ui.departure
	for id: String in data.run.fallen:
		check(not id in departure.eligible_ids() and departure.eligibility(id).contains("永久死亡"), "犬舍出征筛选排除核心已阵亡个体")
	var before: String = Save.read().revision
	var ids := departure.eligible_ids()
	if ids.size() >= 2:
		var members := departure.build_members(ids.slice(0, 2), KITS)
		var breeds: Array = members.members.map(func(member: Dictionary) -> String: return member.breed)
		app._start(breeds, SEED, {}, members.members)
		check(Save.read().revision != before and Save.read().payload.run.fallen == data.run.fallen,
			"更换核心战役仍保留永久死亡记录")
	var afterwards := FileAccess.get_file_as_string(meta_path) if FileAccess.file_exists(meta_path) else ""
	check(original_meta == afterwards, "失败、打开选队与新战役均未写犬舍")


func _carry_status(lethal: bool) -> void:
	var battle := await _select_opening()
	if battle == null:
		return
	var fallen := battle.player_units[0]
	var living := battle.player_units[1]
	var dead_id := String(fallen.get_meta("persistent_dog_id"))
	fallen.take_damage(fallen.hp)
	battle._finish()
	check(Save.read().payload.run.fallen.has(dead_id) and battle.outcome.is_empty(), "战斗尚未结束时也即时保存永久死亡")
	check(battle.grid.get_object_at(Loot.crate_hex("M01")) != null, "本战保留未击破的木箱")
	if lethal:
		living.take_damage(living.hp - 1)
	living.statuses.apply("bleeding", "carry_fixture")
	living.statuses.apply("guard", "carry_fixture")
	for enemy: Unit in battle.enemy_units:
		enemy.take_damage(enemy.hp)
	battle._finish()
	await process_frame
	var data := _load_step("result")
	if data.is_empty():
		return
	check(data.settlement.result.fallen == [dead_id] and data.settlement.result.players[1].injuries == ["bleeding"],
		"控制夹具的胜利结果同时记录阵亡和已知流血")
	check(data.settlement.rewards.size() == 1 and data.settlement.rewards[0].kind == "echoes", "未破坏的木箱没有掉落")
	_press("查看并选择奖励")
	_press("确认领取")
	_press("继续冒险")
	_press("进入下一场战斗")
	await process_frame
	var next: Dictionary = Save.read().payload
	check(next.run.index == 2 and not next.run.encounter.entry_hp.has("P0") and next.units[0].hp == 0,
		"原阵亡队员保持死亡且未计入次战参战")
	if lethal:
		check(next.outcome == "defeat" and next.run.status == "failed" and next.run.fallen.size() == 2,
			"唯一存活犬在次战首回合流血死亡，直接保存新失败")
		check(next.settlement.result.players.size() == 1 and next.settlement.rewards.is_empty() and not is_instance_valid(app.battle_view),
			"开场终局只记录本场参战者，释放战斗且不发奖励")
	else:
		var actor := app.battle_view.battle.player_units[1]
		check(actor.statuses.entries == data.units[1].statuses and actor.statuses.own_turns_started == data.units[1].turns + 1,
			"次战沿用流血与护盾的计时，首回合继续推进")
		check(actor.hp == data.units[1].hp - 2 and actor.stress == data.units[1].stress,
			"继承的流血真实扣血，未重复施加队友死亡压力")


func _collectible() -> void:
	await process_frame
	var grid := Board.Grid.new()
	var field := Field.new()
	field.battlefield_id = "M07"
	field.layout_mode = Field.LayoutMode.OFFSET_RECT_ODD_R
	field.width = 10
	field.height = 8
	field.object_placements.append(Field.offset_to_axial(5, 6))
	grid.battlefield_data = field
	root.add_child(grid)
	var battle := Battle.new()
	root.add_child(battle)
	var run_data := Flow.new_run(SEED, {})
	var error := battle.setup(grid, app.roster, ["CORGI", "GOLDEN_RETRIEVER"], SEED, {}, [], run_data.encounter)
	check(error.is_empty() and battle.crate_hex == Field.offset_to_axial(5, 6), "M07 控制夹具复用真实木箱位置和对象")
	var crate := grid.get_object_at(battle.crate_hex)
	crate.take_damage(crate.hp)
	for enemy: Unit in battle.enemy_units:
		enemy.take_damage(enemy.hp)
	battle._finish()
	var result := battle.result_record()
	var data := Flow.battle_payload(battle.snapshot(), run_data, battle.context)
	Flow.begin(data, result)
	var rewards: Dictionary = Flow.apply(data, "rewards").payload
	var item: Dictionary = rewards.settlement.rewards[1]
	check(item.kind == "collectible" and item.item == "needle_score" and result.sources[1].id == "crate_M07_5_6",
		"针谱拥有独立标识、真实来源与收藏品类型")
	for i in rewards.backpack.size():
		rewards.backpack[i] = {"id": "ration", "count": 5}
	check(Flow.apply(rewards, "claim", {"id": item.id}).payload.is_empty(), "满背包时领取需明确选择替换")
	var discarded := Flow.apply(rewards, "discard", {"id": item.id})
	check(discarded.payload.backpack == rewards.backpack and discarded.payload.settlement.rewards[1].state == "discarded", "放弃收藏品有独立收据且不改背包")
	var received: Dictionary = Flow.apply(rewards, "claim", {"id": item.id, "replace": 3}).payload
	check(received.backpack[3] == {"id": "needle_score", "count": 1} and received.run.echoes == 0,
		"替换指定格，收藏品以物品保存")
	check(Save.commit(received) == OK and Save.read().payload.settlement.rewards[1].state == "claimed",
		"收藏品领取和背包内容从独立存档读取")
	check(Loot.stack_limit("needle_score") == 1 and not Loot.item_description("needle_score").is_empty(),
		"收藏品独立描述和不堆叠槽")
	battle.queue_free()
	grid.queue_free()
	await process_frame


func _legacy() -> void:
	var battle := await start()
	if battle == null:
		return
	check(Save.commit(battle.snapshot()) == OK, "写入 P1 格式的旧核心活动快照")
	app.show_home()
	_press("继续核心战役")
	battle = app.battle_view.battle
	check(battle.context.started_at == null and battle.outcome.is_empty(), "P1 旧活动快照迁移并继续，未知开场时间保留为空")
	_play_to_win(battle, false)
	var terminal := battle.snapshot()
	await process_frame
	check(Save.commit(terminal) == OK, "写入 P1 格式的历史终局")
	app.show_home()
	_press("继续核心战役")
	await process_frame
	var data := _load_step("result")
	if not data.is_empty():
		check(data.settlement.result.legacy_terminal and data.settlement.result.ended_at == null
			and data.settlement.rewards.is_empty(), "旧终局可查看且不会虚构结束时间或补发历史奖励")


func _load_step(step: String) -> Dictionary:
	var saved := Save.read()
	var data: Dictionary = saved.payload
	var valid: bool = String(saved.error).is_empty() and data.get("settlement", {}).get("step", "") == step
	check(valid, "持久化步骤 " + step)
	return data if valid else {}


func _press(label: String) -> void:
	var button := _button(label)
	if button == null:
		return
	check(not button.disabled, "可操作 " + label)
	if not button.disabled:
		button.pressed.emit()


func _button(label: String) -> Button:
	for node in app.screen.find_children("*", "Button", true, false):
		if node.text == label and node.is_visible_in_tree():
			return node
	check(false, "找不到按钮 " + label)
	return null

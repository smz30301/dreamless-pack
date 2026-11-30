extends "res://tests/core/core_fixture.gd"


func run() -> void:
	open_app()
	if "feedback" in OS.get_cmdline_user_args():
		await _feedback()
		finish()
		return
	var battle := await start()
	if battle == null:
		finish()
		return
	check(battle.grid.cells.size() == 48 and battle.actors.size() == 4, "8×6 棋盘，两狗两敌")
	check(battle.active() != null and not battle.active().enemy, "自动进入玩家回合")
	if battle.active() == null:
		finish()
		return
	var actor := battle.active()
	var before := actor.ap
	check(not battle.act(Battle.Action.MOVE, actor.hex_coordinate).is_empty() and actor.ap == before, "拒绝停在占用格且不扣 AP")
	var reachable := battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap)
	var at := reachable[0]
	check(battle.act(Battle.Action.MOVE, at).is_empty() and actor.ap == before - 1 and actor.hex_coordinate == at, "移动真实改变占用并扣 1 AP")
	var enemy := battle.enemy_units[0]
	var adjacent := Vector2i.ZERO
	for option: Vector2i in battle.grid.get_hex_neighbors(actor.hex_coordinate):
		if battle.grid.cells.has(option) and not battle.grid.is_blocked(option) and not battle.grid.is_occupied(option):
			adjacent = option
			break
	battle._move_actor(enemy, adjacent)
	var old_hp := enemy.hp
	check(battle.preview(Battle.Action.ATTACK, enemy.hex_coordinate).contains("预计伤害"), "普攻可预览伤害")
	check(battle.act(Battle.Action.ATTACK, enemy.hex_coordinate).is_empty() and enemy.hp < old_hp and actor.ap == before - 2, "普攻走伤害结算并扣 1 AP")
	check(battle.act(Battle.Action.BRACE, actor.hex_coordinate).is_empty() and actor.statuses.has("guard") and actor.statuses.has("rooted") and actor.ap == before - 3, "戒备扣 1 AP并施盾与定身")
	check(not battle.act(Battle.Action.ATTACK, enemy.hex_coordinate).is_empty(), "用尽行动点后拒绝普通攻击")
	var ap_before_item := actor.ap
	check(not battle.use_item(0, actor).is_empty() and battle.backpack[0].count == 1 and actor.ap == ap_before_item, "拒绝无 AP 用药且保留道具")
	actor.ap = 3
	actor.hp = actor.max_hp - 3
	check(battle.use_item(0, actor).is_empty() and actor.hp == actor.max_hp - 1 and actor.ap == 2 and battle.backpack[0].is_empty(), "口粮真实治疗、扣用量和 AP")
	check(Roster.meets_contract(["heavy_blow", "arcane_bolt", "execute"]) and not Roster.meets_contract(["heavy_blow", "arcane_bolt", "arcane_bolt"]), "技能合同接受三个输出且拒绝重复技能")
	battle.end_turn()
	check(battle.active() != actor or battle.round_number > 1, "结束后进到下一行动位置")
	await _play_from_start()
	await _play_to_defeat()
	finish()


func _feedback() -> void:
	Engine.max_fps = 60
	var battle := await start()
	if battle == null:
		return
	var view := app.battle_view
	var feedback := view.board.feedback
	check(battle.record_feedback, "开启核心战斗反馈")
	if feedback.playing:
		await view.playback_finished
	var actor := battle.active()
	var start_hex := actor.hex_coordinate
	var destination := Battle.INVALID_HEX
	for at: Vector2i in battle.grid.get_movement_range(start_hex, actor.move_range_per_ap):
		if battle.grid.get_shortest_path(start_hex, at, actor.move_range_per_ap).size() >= 2 and not battle.grid.is_hazard(at):
			destination = at
			break
	check(destination != Battle.INVALID_HEX, "有至少两格的合法移动路径")
	if destination == Battle.INVALID_HEX:
		return
	var ap := actor.ap
	view._target(actor.hex_coordinate)
	view._target(destination)
	check(feedback.playing and view.end_button.disabled and actor.hex_coordinate == destination and actor.ap == ap - 1,
		"移动结算后锁定操作，播放逐格路径")
	check(feedback.path_endpoint(actor).is_equal_approx(view.board.surface(start_hex)), "动画从原格起步")
	view._select_action(Battle.Action.BRACE)
	view._end_turn()
	check(actor.ap == ap - 1 and battle.active() == actor, "动画期间重复输入不改变 AP 或顺序")
	await _capture_feedback(feedback, "path", "move")
	if feedback.playing:
		await view.playback_finished
	check(feedback.path_endpoint(actor).is_equal_approx(view.board.surface(destination)) and not view.end_button.disabled
		and battle.feedback_events.is_empty(), "动画落在真实目标格并恢复输入")

	var enemy := battle.enemy_units[0]
	var adjacent := Battle.INVALID_HEX
	for at: Vector2i in battle.grid.get_hex_neighbors(destination):
		if battle.grid.cells.has(at) and not battle.grid.is_blocked(at):
			adjacent = at
			break
	check(adjacent != Battle.INVALID_HEX, "存在用于近战验收的接敌格")
	if adjacent == Battle.INVALID_HEX:
		return
	battle.record_feedback = false
	battle._move_actor(enemy, adjacent)
	battle.record_feedback = true
	view.refresh()
	var enemy_hp := enemy.hp
	view._select_action(Battle.Action.ATTACK)
	view._target(adjacent)
	check(feedback.playing and enemy.hp < enemy_hp and int(enemy.visual_root.demo_hp) == enemy_hp,
		"普攻先结算，血条等到命中帧才减少")
	await _capture_feedback(feedback, "impact", "hit")
	if feedback.playing:
		await view.playback_finished
	check(enemy.visual_root.demo_hp == -1 and enemy.visual_root.demo_offset.is_zero_approx(), "受击后血条和位移复位")

	view._select_action(Battle.Action.BRACE)
	check(feedback.playing and actor.statuses.has("guard"), "戒备有独立出手反馈")
	await _capture_feedback(feedback, "guard", "guard")
	if feedback.playing:
		await view.playback_finished
	var enemy_feedback := false
	for i in 4:
		view._end_turn()
		if feedback.playing:
			enemy_feedback = true
			await view.playback_finished
			break
	check(enemy_feedback and battle.active() != null and not view.end_button.disabled, "敌方行动回放后交回操作")

	actor = battle.active()
	if actor == null:
		return
	battle.record_feedback = false
	for other: Unit in battle.enemy_units:
		if other != enemy and other.is_alive():
			other.take_damage(other.hp)
	enemy.hp = 1
	for at: Vector2i in battle.grid.get_hex_neighbors(actor.hex_coordinate):
		if battle.grid.cells.has(at) and not battle.grid.is_blocked(at):
			battle._move_actor(enemy, at)
			break
	battle.record_feedback = true
	view.refresh()
	view._select_action(Battle.Action.ATTACK)
	view._target(enemy.hex_coordinate)
	check(battle.outcome == "victory" and feedback.playing and enemy.visible, "致命伤后保留敌方棋子播放倒地")
	check(Save.read().payload.run.status == "settlement" and app.settlement_view == null, "致命伤立刻存档，倒地后再切结算页")
	if feedback.playing:
		await view.playback_finished
	await process_frame
	check(app.settlement_view != null, "播放完成进入结算页")


func _capture_feedback(feedback: Node2D, cue: String, file_name: String) -> void:
	for i in 40:
		if not feedback.playing or feedback.cue_kind == cue:
			break
		await process_frame
	check(feedback.cue_kind == cue, "播放反馈 " + file_name)
	var folder := OS.get_environment("DOGDUNGEON_FEEDBACK_CAPTURE")
	if folder.is_empty() or DisplayServer.get_name() == "headless" or feedback.cue_kind != cue:
		return
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image != null and image.save_png(folder.path_join(file_name + ".png")) == OK, "保存反馈截图 " + file_name)


func _play_from_start() -> void:
	var departure := Controller.Setup.Departure.new()
	check(departure.open().is_empty(), "派遣夹具可读取正式个体")
	var ids := departure.eligible_ids()
	var breed: String = departure.kennel.persistent_dogs[ids[0]].breed_template_id
	var second: String = ids.filter(func(id: String) -> bool:
		return departure.kennel.persistent_dogs[id].breed_template_id != breed)[0]
	var kits := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]
	var party := departure.build_members([ids[0], second], kits)
	check(String(party.error).is_empty(), "战术实战使用正式生命与配装")
	if not String(party.error).is_empty():
		return
	app._start(party.members.map(func(member: Dictionary) -> String: return member.breed), 2235, {}, party.members)
	await process_frame
	var view := app.battle_view
	var battle := view.battle
	var skills_used := 0
	for turn in 24:
		if not battle.outcome.is_empty():
			break
		var actor := battle.active()
		for action in 3:
			if not battle.outcome.is_empty() or actor.ap == 0:
				break
			if battle.skill_for(1).id == "mend" and battle.skill_reason(1).is_empty():
				var wounded := battle.player_units.filter(func(unit: Unit) -> bool:
					return unit.is_alive() and unit.hp * 2 <= unit.max_hp and unit in battle.skill_targets(1, unit.hex_coordinate))
				if not wounded.is_empty():
					view._select_skill(1)
					view._target(wounded[0].hex_coordinate)
					continue
			var enemy := _nearest_enemy(battle, actor)
			var at := enemy.hex_coordinate
			var slot := 0
			if battle.skill_reason(slot).is_empty() and not battle.skill_targets(slot, at).is_empty():
				var ap := actor.ap
				var skill := battle.skill_for(slot)
				view._select_skill(slot)
				view._target(at)
				check(actor.ap == ap - skill.ap_cost and actor.skill_cooldowns[skill.id] == skill.cooldown, "真实施放技能并进入冷却")
				skills_used += 1
				continue
			if battle.action_reason(Battle.Action.ATTACK, at).is_empty():
				view._select_action(Battle.Action.ATTACK)
				view._target(at)
				continue
			var distances: Dictionary = battle.grid.navigation_costs(at)
			var destination: Vector2i = actor.hex_coordinate
			for step: Vector2i in battle.grid.get_movement_range(actor.hex_coordinate, actor.move_range_per_ap):
				if int(distances.get(step, 999)) < int(distances.get(destination, 999)):
					destination = step
			if destination == actor.hex_coordinate:
				if battle.action_reason(Battle.Action.BRACE, actor.hex_coordinate).is_empty():
					view._select_action(Battle.Action.BRACE)
				break
			view._select_action(Battle.Action.MOVE)
			view._target(destination)
		if battle.outcome.is_empty():
			view._end_turn()
	var result := battle.outcome
	if result != "victory":
		print("TACTICAL OUTCOME ", result, " round ", battle.round_number, " ", battle.log_lines, " ",
			battle.actors.map(func(unit: Unit) -> Array: return [unit.display_name, unit.hp, unit.hex_coordinate]))
	await process_frame
	check(skills_used > 0 and result == "victory", "从实际开场部署走完一场胜利")
	check(not is_instance_valid(view) and app.settlement_view.result.outcome == "victory", "战斗结束释放节点并显示独立结算结果")
	app.show_home()
	check(app.restore_data.get("outcome") == "victory", "结算后能返回主界面并查询上局")


func _nearest_enemy(battle: Battle, actor: Unit) -> Unit:
	var nearest: Unit
	var distance := 999
	for candidate in battle.enemy_units:
		var steps := battle.grid.hex_distance(actor.hex_coordinate, candidate.hex_coordinate)
		if candidate.is_alive() and steps < distance:
			nearest = candidate
			distance = steps
	return nearest


func _play_to_defeat() -> void:
	var battle := await start()
	if battle == null:
		return
	var view := app.battle_view
	for turn in 30:
		if not battle.outcome.is_empty():
			break
		view._end_turn()
	var result := battle.outcome
	await process_frame
	check(result == "defeat" and not is_instance_valid(view), "空过回合可触发战败并释放战斗")
	app.show_home()
	check(app.restore_data.get("outcome") == "defeat", "战败结算可返回主界面")

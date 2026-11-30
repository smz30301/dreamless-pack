extends "res://tests/core/core_fixture.gd"


func run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not arguments.is_empty():
		await _cross_process(arguments[0])
		finish()
		return
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/core_campaign.tscn", "项目正式入口为核心")
	open_app()
	await _exercise_opening()
	var battle := await start()
	if battle == null:
		finish()
		return
	var view := app.battle_view
	check(view.skill_buttons.size() == 3 and not view.backpack_button.disabled, "HUD 只提供三个技能槽并有背包操作")
	var actor := battle.active()
	view._open_backpack()
	var before := actor.ap
	view._target(actor.hex_coordinate)
	check(view.board.suspended and actor.ap == before, "背包独占输入且打开不消耗 AP")
	view._close_backpack()
	check(not view.board.suspended, "背包关闭恢复输入")
	var snapshot := battle.snapshot()
	check(app._save_active_battle() == OK, "核心快照原子替换")
	var encoded := JSON.stringify(Save.read().payload)
	check(not encoded.contains("used_card") and not encoded.contains("deck") and not encoded.contains("draw_pile"), "新存档不保存旧战斗字段")
	view.return_requested.emit()
	check(app.confirmation != null and not view.is_processing_input(), "返回确认暂停战斗输入")
	app._dismiss()
	check(view.is_processing_input() and is_instance_valid(app.battle_view), "取消返回保留战斗及输入")
	view.return_requested.emit()
	app._confirm()
	await process_frame
	check(not is_instance_valid(view) and app.battle_view == null and not app.restore_data.is_empty(), "返回释放战斗节点，保留可继续状态")
	app._resume()
	await process_frame
	if is_instance_valid(app.battle_view):
		var restored := app.battle_view.battle.snapshot()
		for key: String in snapshot:
			if snapshot[key] != restored[key]:
				print("Mismatch ", key, " before=", snapshot[key], " after=", restored[key])
	else:
		for child: Node in app.screen.get_children():
			if child is Label:
				print("Screen ", child.text)
	check(is_instance_valid(app.battle_view) and app.battle_view.battle.snapshot() == snapshot, "恢复后快照与保存内容一致")
	check(not ResourceLoader.has_cached("res://cards/card_data.gd") and not ResourceLoader.has_cached("res://cards/deck_manager.gd"), "核心启动、战斗、存档未加载卡牌资源")
	var original := FileAccess.get_file_as_string(Save.PATH)
	var bad := FileAccess.open(Save.PATH, FileAccess.WRITE)
	bad.store_string("{invalid")
	bad.close()
	check(not Save.read().error.is_empty() and FileAccess.get_file_as_string(Save.PATH) == "{invalid", "损坏新档被拒绝且保持原样")
	var reset := FileAccess.open(Save.PATH, FileAccess.WRITE)
	reset.store_string(original)
	reset.close()
	for path: String in [app.LAB, app.SANDBOX]:
		app.show_tools()
		app._open_tool(path)
		await process_frame
		check(app.screen.get_child_count() == 2 and app.screen.get_child(1).get_child_count() == 1, "开发工具独立运行 " + path)
		app.show_home()
		await process_frame
	check(FileAccess.get_file_as_string(Save.PATH) == original, "旧工具不覆盖新核心存档")
	finish()


func _cross_process(mode: String) -> void:
	open_app()
	if mode == "write":
		check(not FileAccess.file_exists(Save.PATH), "独立目录无预置核心档")
		app.show_team()
		var setup := app.setup_ui
		var ids := setup.departure.eligible_ids()
		_choose(setup, "Dog1", ids[0])
		_choose(setup, "Dog2", ids[1])
		setup.next_button.pressed.emit()
		_equip(setup)
		setup.next_button.pressed.emit()
		await _type_seed(setup.seed_input, "812304")
		setup.next_button.pressed.emit()
		setup.next_button.pressed.emit()
		await process_frame
		var battle := app.battle_view.battle
		var actor := battle.active()
		check(battle.act(Battle.Action.BRACE, actor.hex_coordinate).is_empty(), "跨进程测试保存真实戒备回合")
	else:
		check(mode == "restore" and not app.restore_data.is_empty(), "进程重启后识别新版本存档")
		if app.restore_data.is_empty():
			return
		app._resume()
		await process_frame
		check(is_instance_valid(app.battle_view) and app.battle_view.battle.active().statuses.has("guard"), "跨进程恢复护盾、回合与位置")
		check(app.battle_view.battle.seed_value == 812304 and app.battle_view.battle.skill_ids(1) == ["arcane_bolt", "mend", "brace"], "跨进程恢复所选 Seed 与真实配装")
	if is_instance_valid(app.battle_view):
		var snapshot := app.battle_view.battle.snapshot()
		print("CORE SNAPSHOT ", JSON.stringify(snapshot).sha256_text())


func _exercise_opening() -> void:
	var directory := Controller.Setup.Departure
	var kennel := directory.Kennel.defaults(true)
	check(directory.Individuals.ensure_initialized(kennel, "core-setup-checks").is_empty(), "用既有犬舍规则生成隔离测试个体")
	var ids := directory.Individuals.eligible_ids(kennel)
	var resting: String = ids.pop_back()
	kennel.persistent_dogs[resting].rest_adventures_remaining = 1
	var fixture := JSON.stringify({"meta_version": 2, "kennel_data": kennel,
		"skill_research": {"version": 1, "initialized": true, "origin": "NEW", "purchases": {}},
		"unlocked_content": {"skills": ["heavy_blow", "bodyguard", "cleave", "arcane_bolt", "mend", "brace", "execute"]}})
	var saved := FileAccess.open(directory.META_PATH, FileAccess.WRITE)
	saved.store_string(fixture)
	saved.close()
	app.show_team()
	var setup := app.setup_ui
	check(setup.profile_error.is_empty() and setup.departure.eligible_ids().size() == 3, "只读接入正式结构并排除休整个体")
	check(not setup.departure.eligibility(resting).is_empty() and not setup.departure.provisional, "休整个体保留档案且不可派遣")
	check(setup.next_button.disabled and setup.seed_text.is_valid_int(), "默认生成整数 Seed，未选队员不能继续")
	_choose(setup, "Dog1", ids[0])
	_choose(setup, "Dog2", ids[0])
	check(setup.next_button.disabled and setup.feedback.text.contains("同一只"), "同一个体不能占两个位置")
	_choose(setup, "Dog2", "")
	check(setup.next_button.disabled, "队员可取消")
	_choose(setup, "Dog2", ids[1])
	check(setup.team_details[0].text.contains("法术 ?") and not setup.next_button.disabled, "个体资料保留未揭示属性并可继续")
	setup.next_button.pressed.emit()
	check(setup.page == Controller.Setup.Page.SKILLS and "execute" in setup.departure.skills and "binding_curse" not in setup.departure.skills, "旧研究权限控制新开局技能池")
	_choose(setup, "Skill1_1", "arcane_bolt")
	_choose(setup, "Skill1_2", "heavy_blow")
	_choose(setup, "Skill1_3", "cleave")
	check(not setup.next_button.disabled, "三个输出技能可直接确认，不再校验职责")
	_choose(setup, "Skill1_3", "")
	check(not setup.next_button.disabled and setup.feedback.text.is_empty(), "空技能槽可直接确认，三槽不再强制填满")
	_choose(setup, "Skill1_1", "")
	check(not setup.next_button.disabled and setup.kits[0] == ["", "heavy_blow", ""], "只装备 W 时保留固定槽位")
	_choose(setup, "Skill1_2", "")
	check(not setup.next_button.disabled and setup.skill_details[0].text.contains("可以留空"), "零技能配装也可出发")
	_choose(setup, "Skill1_1", "heavy_blow")
	_choose(setup, "Skill1_2", "heavy_blow")
	check(setup.next_button.disabled and setup.feedback.text.contains("不能重复"), "重复技能仍被拒绝")
	_equip(setup)
	check(not setup.next_button.disabled and setup.skill_details[1].text.contains("冷却"), "两犬各三槽可更换，页面展示效果与冷却")
	setup.next_button.pressed.emit()
	await _type_seed(setup.seed_input, "-1")
	check(setup.next_button.disabled, "非法 Seed 给出提示")
	await _type_seed(setup.seed_input, "812304")
	setup.next_button.pressed.emit()
	check(setup.page == Controller.Setup.Page.CONFIRM and setup.seed_text == "812304", "手动 Seed 进入最终核对")
	setup._back()
	setup.next_button.pressed.emit()
	check(setup.kits[1] == ["arcane_bolt", "mend", "brace"], "返回修改保留两套配装")
	setup.next_button.pressed.emit()
	await process_frame
	var battle := app.battle_view.battle
	check(battle.seed_value == 812304 and battle.skill_ids(0) == ["heavy_blow", "bodyguard", "cleave"] and battle.skill_ids(1) == ["arcane_bolt", "mend", "brace"], "确认后的六个技能和 Seed 进入 P1 战斗")
	var first := battle.player_units[0]
	var expected_hp := directory.Specials.normal_hp(int(kennel.persistent_dogs[ids[0]].base_stats.max_hp))
	check(first.get_meta("persistent_dog_id") == ids[0] and first.max_hp == expected_hp, "战斗保留被选个体身份和换算后的核心生命值")
	check(battle.skill_for(0).id == battle.skill_ids(battle.active().stable_order)[0], "实际 HUD 与选定配装一致")
	var empty_index := battle.active().stable_order
	var kept: String = battle.departure[empty_index].skills[2]
	battle.departure[empty_index].skills[2] = ""
	check(battle.skill_for(2) == null and battle.skill_reason(2) == "该槽未装备技能。", "空槽拒绝施放且提示未装备")
	battle.departure[empty_index].skills[2] = kept
	var snapshot := battle.snapshot()
	app._start(battle.team, battle.seed_value, {}, battle.departure)
	await process_frame
	check(app.battle_view.battle.snapshot() == snapshot, "同队伍、配装与 Seed 复现初始化快照")
	app.show_home()
	app._resume()
	await process_frame
	check(app.battle_view.battle.snapshot() == snapshot, "V1 新可选字段随存档恢复")
	app.show_team()
	setup = app.setup_ui
	_choose(setup, "Dog1", ids[0])
	_choose(setup, "Dog2", ids[1])
	setup.next_button.pressed.emit()
	for slot in range(1, 4):
		_choose(setup, "Skill1_%d" % slot, "")
	_choose(setup, "Skill2_1", "")
	_choose(setup, "Skill2_2", "mend")
	_choose(setup, "Skill2_3", "")
	for page in 3:
		setup.next_button.pressed.emit()
	if app.pending_start:
		app._confirm()
	await process_frame
	check(is_instance_valid(app.battle_view), "确认新开局后成功建立战斗")
	if not is_instance_valid(app.battle_view):
		return
	battle = app.battle_view.battle
	check(battle.skill_ids(0) == ["", "", ""] and battle.skill_ids(1) == ["", "mend", ""],
		"零技能和仅 W 从正式入口进入战斗")
	var active := battle.active()
	var ap := active.ap
	var empty_key := InputEventKey.new()
	empty_key.keycode = KEY_Q
	empty_key.pressed = true
	root.push_input(empty_key)
	await process_frame
	check(app.battle_view.skill_buttons[0].disabled and active.ap == ap, "空槽按钮和热键均不消耗 AP")
	app.show_home()
	app._resume()
	await process_frame
	check(app.battle_view.battle.skill_ids(0) == ["", "", ""] and app.battle_view.battle.skill_ids(1) == ["", "mend", ""],
		"续档完整保留空槽与 W 技能")
	check(FileAccess.get_file_as_string(directory.META_PATH) == fixture, "选队、开始和恢复不写正式犬舍档")
	check(not ResourceLoader.has_cached("res://cards/card_data.gd") and not ResourceLoader.has_cached("res://cards/deck_manager.gd"), "恢复开局未重新加载卡牌运行类")


func _equip(setup: Control) -> void:
	var kits := [["heavy_blow", "bodyguard", "cleave"], ["arcane_bolt", "mend", "brace"]]
	for index in 2:
		for slot in 3:
			_choose(setup, "Skill%d_%d" % [index + 1, slot + 1], kits[index][slot])


func _choose(setup: Control, name: String, id: String) -> void:
	var selector := setup.find_child(name, true, false) as OptionButton
	for index in selector.item_count:
		if selector.get_item_metadata(index) == id:
			selector.select(index)
			selector.item_selected.emit(index)
			return
	check(false, "找不到指定的可用身份或技能")


func _type_seed(field: LineEdit, value: String) -> void:
	await process_frame
	field.grab_focus()
	field.select_all()
	for character: String in value:
		var event := InputEventKey.new()
		event.pressed = true
		event.unicode = character.unicode_at(0)
		event.keycode = event.unicode as Key
		root.push_input(event)
	await process_frame

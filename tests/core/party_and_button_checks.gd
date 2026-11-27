extends "res://tests/core/map_fixture.gd"

const Recruitment = preload("res://run/core_recruitment.gd")
const Questions = preload("res://run/core_question_events.gd")
const Economy = preload("res://run/core_economy.gd")


func run() -> void:
	open_app(true, true, true, true)
	await _buttons()
	app.show_team()
	var setup := app.setup_ui
	var ids := setup.departure.eligible_ids().slice(0, 4)
	check(ids.size() == 4, "初始犬舍可组成四犬队")
	if ids.size() != 4:
		finish()
		return
	for index in 4:
		setup._pick_dog(index, ids[index])
	for resolution: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
		root.size = resolution
		await process_frame
		await process_frame
		check(not setup.next_button.disabled and app.get_viewport_rect().encloses(setup.next_button.get_global_rect()),
			"%dx%d 选四犬后可继续 · 按钮 %s · 视口 %s" % [resolution.x, resolution.y, setup.next_button.get_global_rect(), app.get_viewport_rect()])
	var kits := ids.map(func(id: String) -> Array: return setup.departure.initial_loadout(id))
	check(not setup.departure.build_members([ids[0], ids[1], ids[1]], kits.slice(0, 3)).error.is_empty(), "拒绝重复个体")
	check(not setup.departure.build_members(ids + [ids[0]], kits + [kits[0]]).error.is_empty(), "拒绝五犬队")
	var members: Array = setup.departure.build_members(ids, kits).members
	_recruit(members)
	await _battle(members)
	finish()


func _buttons() -> void:
	var parent := HBoxContainer.new()
	app.add_child(parent)
	var button := Button.new()
	button.text = "测试按钮"
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(button)
	var selector := OptionButton.new()
	parent.add_child(selector)
	await process_frame
	check(button.offset_transform_visual_only and selector.offset_transform_visual_only, "普通按钮和下拉按钮自动接入")
	var before := button.get_global_rect()
	button.mouse_entered.emit()
	await create_timer(0.20).timeout
	check(button.offset_transform_scale.x > 1.0 and button.modulate.r > 1.0, "悬停放大并变亮 · %s · %s" % [button.offset_transform_scale, button.modulate])
	button.button_down.emit()
	check(button.offset_transform_scale.is_equal_approx(Vector2(0.95, 0.95))
		and button.offset_transform_position == Vector2(0, 3) and button.modulate.r < 1.0, "按下即下沉、缩至 95% 并变暗")
	check(before == button.get_global_rect(), "动效保持布局和点按范围")
	button.button_up.emit()
	await create_timer(0.21).timeout
	check(button.offset_transform_scale.is_equal_approx(Vector2.ONE) and button.offset_transform_position.is_zero_approx(),
		"松手回弹并回到标准位置")
	var player: AudioStreamPlayer = root.get_node("ButtonFeedback").click
	check(player.stream.get_length() > 0.05 and player.stream.get_length() < 0.07, "点击声长约 60 毫秒")
	button.disabled = true
	button.button_down.emit()
	check(button.offset_transform_scale.is_equal_approx(Vector2.ONE), "禁用按钮不会触发按入反馈")
	parent.queue_free()
	await process_frame


func _recruit(members: Array) -> void:
	var data := Adventure.create(2235, members.slice(0, 3), {}, {}, true, true, true)
	var node := {"id": "fixture", "content": "CH3_01"}
	Economy.change(data, "echoes", "fixture-funds", "fixture", "测试", 40)
	var incoming := Questions._recruit_decoy(data, node, {"member": 3})
	check(incoming.is_empty() and data.departure.size() == 4 and data.units[3].id == "P3"
		and data.run.profile.dogs.is_empty() and data.run.echoes == 28, "替身补入第四席，无队员离队")
	check(not Recruitment.valid_slot(data, 4) and not Questions._recruit_decoy(data, node, {"member": 0}).is_empty(),
		"满员拒绝第五席，替身拒绝重复招募")
	check(Save.commit(data) == OK and data.departure == Save.read().get("payload", {}).get("departure", []),
		"替身加入后的四犬快照可读")


func _battle(members: Array) -> void:
	var data := Adventure.create(2235, members, {}, {}, true, true, true)
	data = Adventure.apply(data, "starting", {"id": "R06"}).payload
	data.run.demo.pending_ap = 3
	var entered := Adventure.apply(data, "enter", {"id": Route.reachable(data.run.demo)[0]})
	check(entered.error.is_empty() and Save.commit(entered.payload) == OK, "四犬待战与第四席 AP 惩罚写入存档")
	app._resume()
	check(is_instance_valid(app.battle_view), "四犬待战档重新部署")
	if not is_instance_valid(app.battle_view):
		return
	var battle := app.battle_view.battle
	var occupied := {}
	for dog: Unit in battle.player_units:
		occupied[dog.hex_coordinate] = true
	check(occupied.size() == 4 and battle.player_units[3].marker == "D", "四犬在不同格且第四犬标记 D")
	check(Save.read().get("payload", {}).get("run", {}).get("status") == "battle", "四犬战中快照可读")
	app._resume()
	check(is_instance_valid(app.battle_view) and app.battle_view.battle.player_units.size() == 4, "战中续档恢复四犬")
	if not is_instance_valid(app.battle_view):
		return
	battle = app.battle_view.battle
	for enemy: Unit in battle.enemy_units:
		if enemy.is_alive():
			enemy.take_damage(enemy.hp)
	battle._check_outcome()
	battle._publish_progress()
	var settlement: Dictionary = Save.read().get("payload", {}).get("settlement", {})
	check(settlement.get("result", {}).get("players", []).size() == 4, "四犬战后结算可读")

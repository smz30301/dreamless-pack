extends Control

signal exit_requested

const Session = preload("res://content_integration/campaign_run.gd")
const Content = preload("res://content_integration/battle_content.gd")
const RouteView = preload("res://content_integration/route_view.gd")
const RewardView = preload("res://run/run_node_ui.gd")
const AnimationSettings = preload("res://presentation/animation_settings.gd")
const BattleSnapshot = preload("res://run/battle_save_snapshot.gd")
const MapSnapshot = preload("res://content_integration/map_checkpoint.gd")

var save_directory: String = Session.Store.DIRECTORY
var session: Session
var animation := AnimationSettings.new()
var battle: Node
var route: RouteView
var reward_view: RewardView
var status_label: Label
var progress_label: Label
var launch_button: Button
var exit_button: Button
var save_button: Button
var finish_button: Button
var return_button: Button
var restart_button: Button
var dismiss_button: Button
var dismiss_select: OptionButton
var map_controls: VBoxContainer
var interaction_select: OptionButton
var floor_select: OptionButton
var operate_button: Button
var objective_label: Label
var battle_host: SubViewportContainer
var battle_viewport: SubViewport
var confirm: ConfirmationDialog
var checkpoint_timer: Timer
var checkpoint_pending: bool = false
var write_failed: bool = false
var loaded: bool = false
var _refresh_queued: bool = false
var _pending_result: RefCounted


func _ready() -> void:
	session = Session.new(save_directory)
	loaded = session.open()
	_build_ui()
	if not loaded:
		status_label.text = session.error
		_update_view()
		return
	route.restore_controls(session.selection)
	if session.state != null and session.state.run_phase == Session.State.RunPhase.IN_BATTLE:
		var restored := session.restore_battle()
		if restored != null: _mount(restored, false)
		else:
			loaded = false
			_notice("无法装配测试检查点，已保留档案。")
			_update_view()
	else:
		_update_view()
		if launch_button.visible: launch_button.grab_focus()
		elif reward_view.visible: reward_view.skip_button.grab_focus()


func request_exit() -> void:
	if _pending_result != null:
		status_label.text = "正在提交战斗结算，请稍候。"
		return
	if loaded and is_instance_valid(battle) and not _save(): return
	if write_failed: return
	if exit_requested.get_connections().is_empty(): get_tree().quit()
	else: exit_requested.emit()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color("101924")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side: String in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	margin.add_child(column)
	var header := HFlowContainer.new()
	column.add_child(header)
	var title := _label(header, "内容整合战役", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exit_button = _button(header, "保存并关闭整合战役", request_exit)
	progress_label = _label(column, "")
	status_label = _label(column, "")
	status_label.add_theme_color_override("font_color", Color("ffd78a"))
	status_label.hide()
	route = RouteView.new()
	column.add_child(route)
	map_controls = VBoxContainer.new()
	column.add_child(map_controls)
	objective_label = _label(map_controls, "")
	var map_actions := HFlowContainer.new()
	map_controls.add_child(map_actions)
	interaction_select = OptionButton.new()
	interaction_select.fit_to_longest_item = false
	interaction_select.custom_minimum_size = Vector2(190, 40)
	interaction_select.accessibility_name = "地图机关或交互目标"
	map_actions.add_child(interaction_select)
	interaction_select.item_selected.connect(func(_index: int) -> void: _update_map_status())
	operate_button = _button(map_actions, "操作所选机关（1 AP）", _operate)
	floor_select = OptionButton.new()
	floor_select.accessibility_name = "战斗棋盘楼层"
	map_actions.add_child(floor_select)
	for label: String in ["所有楼层", "第 0 层", "第 1 层", "第 2 层"]: floor_select.add_item(label)
	floor_select.select(0)
	floor_select.item_selected.connect(func(index: int) -> void:
		if is_instance_valid(battle):
			battle.grid.active_floor = index - 1
			battle.grid.update_projection())
	battle_host = SubViewportContainer.new()
	battle_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	battle_host.stretch = true
	column.add_child(battle_host)
	battle_viewport = SubViewport.new()
	battle_viewport.size = Vector2i(1152, 700)
	battle_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	battle_host.add_child(battle_viewport)
	battle_host.resized.connect(_fit_viewport)
	var footer := HFlowContainer.new()
	column.add_child(footer)
	launch_button = _button(footer, "开始测试 Run", _start_or_enter)
	save_button = _button(footer, "保存测试进度", _save)
	finish_button = _button(footer, "结束本次测试 Run", func() -> void:
		_ask("确定结束这次测试 Run？已发生的战斗和个体结果将写入测试犬舍。", _finish))
	dismiss_select = OptionButton.new()
	dismiss_select.accessibility_name = "选择离队成员"
	dismiss_select.custom_minimum_size.x = 140
	footer.add_child(dismiss_select)
	dismiss_button = _button(footer, "安排离队", func() -> void:
		if dismiss_select.selected < 0: return
		var member_id := str(dismiss_select.get_selected_metadata())
		_ask("确认该成员离队？这只小狗会在测试犬舍记为失踪。", func() -> void:
			_show_action_result(session.dismiss(member_id))))
	return_button = _button(footer, "重新显示奖励", _update_view)
	restart_button = _button(footer, "返回测试犬舍", func() -> void:
		_show_action_result(session.new_session())
		if launch_button.visible: launch_button.grab_focus())
	confirm = ConfirmationDialog.new()
	confirm.title = "内容整合战役"
	confirm.ok_button_text = "确认"
	confirm.cancel_button_text = "取消"
	add_child(confirm)
	reward_view = RewardView.new()
	add_child(reward_view)
	reward_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	reward_view.configure_presentation(animation)
	reward_view.choice_selected.connect(_on_card)
	reward_view.skip_requested.connect(func() -> void: _on_card(""))
	reward_view.next_requested.connect(_return_to_route)
	reward_view.hide()
	checkpoint_timer = Timer.new()
	checkpoint_timer.one_shot = true
	checkpoint_timer.wait_time = 0.18
	add_child(checkpoint_timer)
	checkpoint_timer.timeout.connect(_try_pending_checkpoint)


func _update_view() -> void:
	var state := session.state
	var fighting := is_instance_valid(battle)
	var reward := state != null and state.run_phase == Session.State.RunPhase.CARD_REWARD
	var on_route := state != null and state.run_phase == Session.State.RunPhase.ROUTE_SELECTION
	var terminal := state != null and state.run_outcome != "IN_PROGRESS"
	status_label.visible = not status_label.text.is_empty()
	route.visible = not fighting
	map_controls.visible = fighting
	battle_host.visible = fighting
	launch_button.visible = loaded and (state == null or on_route)
	launch_button.disabled = write_failed
	launch_button.text = "进入下一场战斗" if on_route else "开始测试 Run"
	finish_button.visible = loaded and on_route
	finish_button.disabled = write_failed
	restart_button.visible = loaded and terminal
	restart_button.disabled = write_failed
	save_button.visible = loaded and state != null
	return_button.visible = reward and not reward_view.visible
	dismiss_button.visible = on_route and state.living_members().size() > 1
	dismiss_button.disabled = write_failed
	dismiss_select.visible = dismiss_button.visible
	if dismiss_button.visible:
		dismiss_select.clear()
		for member: RefCounted in state.living_members():
			dismiss_select.add_item(member.display_name)
			dismiss_select.set_item_metadata(dismiss_select.item_count - 1, member.run_member_id)
		dismiss_select.select(0)
	if not fighting: route.show_team(session.kennel, state)
	if state == null:
		progress_label.text = "测试犬舍与独立存档 · 请选择地图、敌人和两只出战小狗"
	else:
		var stage := "战斗中" if fighting else "卡牌奖励" if reward else "整合路线"
		if terminal: stage = "测试战败" if state.run_outcome == "DEFEAT" else "测试已结束"
		progress_label.text = "%s · 已完成 %d 场 · 食物 %d · 货币 %d · 共享牌库 %d 张" % [stage,
			state.completed_battles.size(), state.supply.food, state.supply.currency, state.run_deck_state.card_definition_ids.size()]
		if fighting: progress_label.text += " · Seed %d" % session.selection.seed
	if reward:
		_show_reward()
	else:
		reward_view.hide()


func _start_or_enter() -> void:
	if write_failed: return
	if route.enemy_ids.is_empty():
		_notice("请先加入至少一名敌人。")
		return
	if session.state == null and not session.start(int(route.seed_input.value), route.selected_dogs()):
		_notice(session.error)
		return
	var prepared := session.begin_battle(route.map_id(), route.enemy_ids, int(route.seed_input.value))
	if prepared == null:
		_notice(session.error)
		_update_view()
		return
	_mount(prepared, true)


func _mount(prepared: Node, save_on_stable: bool) -> void:
	if prepared == null: return
	battle = prepared
	battle.animation_settings = animation
	battle.battle_finished.connect(_on_battle_finished)
	battle.member_fled.connect(_on_fled)
	battle.combat_event.connect(_on_combat_event)
	interaction_select.clear()
	var definition: Resource = Content.map_by_id(session.selection.map_id)
	for item: Dictionary in Content.interactions(definition):
		interaction_select.add_item(str(item.label))
		interaction_select.set_item_metadata(interaction_select.item_count - 1, item.id)
	interaction_select.visible = interaction_select.item_count > 0
	operate_button.visible = interaction_select.visible
	if interaction_select.visible: interaction_select.select(0)
	_notice("")
	_update_view()
	_fit_viewport()
	battle_viewport.add_child(battle)
	if battle.grid != null: floor_select.select(battle.grid.active_floor + 1)
	if battle.presentation != null:
		battle.presentation.busy_changed.connect(func(_busy: bool) -> void: _queue_map_refresh())
	_queue_map_refresh()
	if save_on_stable and _pending_result == null: _queue_checkpoint()


func _fit_viewport() -> void:
	if battle_host.size.x < 1.0 or battle_host.size.y < 1.0: return
	var aspect: float = battle_host.size.x / battle_host.size.y
	var height := maxf(680, 1160 / aspect)
	battle_viewport.size_2d_override = Vector2i(roundi(height * aspect), roundi(height))
	battle_viewport.size_2d_override_stretch = true


func _on_combat_event(event: Dictionary) -> void:
	_queue_map_refresh()
	if event.kind == "DEATH" and event.get("unit", {}).get("team") == "player": _queue_checkpoint()


func _on_fled(id: String, hp: int, stress: int) -> void:
	if session.state.record_flee(id, hp, stress): _queue_checkpoint()


func _queue_map_refresh() -> void:
	if _refresh_queued: return
	_refresh_queued = true
	_update_map_status.call_deferred()


func _update_map_status() -> void:
	_refresh_queued = false
	if not is_instance_valid(battle): return
	var runtime: RefCounted = battle.get_meta("lab_mechanism")
	if runtime.grid == null: return
	var definition: Resource = battle.grid.blueprint
	var note: String = runtime.status_text.replace("\n", " · ")
	objective_label.text = "%s · %s\n%s" % [definition.battlefield.display_name, definition.objective_text, note]
	operate_button.disabled = not Content.can_operate(battle, str(interaction_select.get_selected_metadata()))


func _operate() -> void:
	if not is_instance_valid(battle) or not battle._can_player_act(): return
	var success: bool = Content.operate(battle, str(interaction_select.get_selected_metadata()))
	_notice("" if success else "当前无法操作。请检查行动点、同层距离及机关占位。")
	_queue_map_refresh()


func _on_battle_finished(result: RefCounted) -> void:
	if _pending_result != null: return
	_pending_result = result
	checkpoint_timer.stop()
	checkpoint_pending = false
	_settle_battle.call_deferred(battle)


func _settle_battle(source: Node) -> void:
	if not is_instance_valid(source) or source != battle: return
	if source.presentation_busy(): await source.presentation.drain()
	if not is_inside_tree() or not is_instance_valid(source) or source != battle: return
	var committed := session.settle(_pending_result)
	if not committed and session.state.run_phase == Session.State.RunPhase.IN_BATTLE:
		_notice(session.error)
		return
	_pending_result = null
	_release_battle()
	_show_action_result(committed, "本场战斗已结算")


func _show_reward(choice: String = "") -> void:
	if session.reward == null: return
	reward_view.show()
	if session.reward.resolved:
		var row := session.reward.last_change
		var text := "获得 %s · 共享牌库 %d → %d 张" % [row.display_name, row.deck_size_before, row.deck_size_after] if row.type == "ADD" else "已跳过卡牌奖励。"
		reward_view.show_change(text, choice, not choice.is_empty())
		reward_view.next_button.disabled = write_failed or reward_view.presentation_busy()
	else:
		reward_view.show_card_offer(session.reward.get_offer(), session.state.run_deck_state, "胜利 · 卡牌奖励")
	if write_failed:
		reward_view.hide()
		save_button.grab_focus()


func _on_card(id: String) -> void:
	if write_failed: return
	var committed := session.choose_card(id)
	if not committed and (session.reward == null or not session.reward.resolved): return
	write_failed = not committed
	_notice(session.error if write_failed else "")
	_show_reward(id)


func _return_to_route() -> void:
	if write_failed: return
	_show_action_result(session.return_to_route(), "可选择下一场战斗")
	if launch_button.visible: launch_button.grab_focus()


func _finish() -> void:
	_show_action_result(session.finish(), "测试犬舍已写入本次结果")


func _save() -> bool:
	if not loaded: return false
	if not session.checkpoint(battle):
		_notice(session.error)
		return false
	write_failed = false
	checkpoint_pending = false
	checkpoint_timer.stop()
	_notice("已保存测试进度")
	if not is_instance_valid(battle): _update_view()
	return true


func _queue_checkpoint() -> void:
	checkpoint_pending = true
	if checkpoint_timer.is_stopped(): checkpoint_timer.start()


func _try_pending_checkpoint() -> void:
	if not checkpoint_pending or not is_instance_valid(battle) or _pending_result != null: return
	if not BattleSnapshot.safe_error(battle).is_empty() or not MapSnapshot.safe_error(battle.get_meta("lab_mechanism", null)).is_empty():
		checkpoint_timer.start()
		return
	checkpoint_pending = false
	if not session.checkpoint(battle): _notice(session.error)


func _show_action_result(committed: bool, message: String = "") -> void:
	write_failed = not committed and not session.store.error.is_empty()
	_notice(message if committed else session.error)
	_update_view()


func _release_battle() -> void:
	if not is_instance_valid(battle): return
	battle.shutdown()
	battle.free()
	battle = null


func _exit_tree() -> void:
	if is_instance_valid(battle): battle.shutdown()


func _ask(message: String, action: Callable) -> void:
	for connection: Dictionary in confirm.confirmed.get_connections(): confirm.confirmed.disconnect(connection.callable)
	confirm.dialog_text = message
	confirm.confirmed.connect(action, CONNECT_ONE_SHOT)
	confirm.popup_centered(Vector2i(460, 180))


func _notice(message: String) -> void:
	status_label.text = message
	status_label.visible = not message.is_empty()


func _label(parent: Control, value: String, font_size: int = 16) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	parent.add_child(label)
	return label


func _button(parent: Control, value: String, handler: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size.y = 42
	parent.add_child(button)
	button.pressed.connect(handler)
	return button

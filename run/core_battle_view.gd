extends VBoxContainer

signal return_requested
signal progress_changed(snapshot: Dictionary)
signal playback_finished

const Battle = preload("res://run/core_battle.gd")
const Board = preload("res://run/core_board_view.gd")
const Roster = preload("res://run/core_roster.gd")
const Status = preload("res://run/core_status.gd")
const Loot = preload("res://run/core_loot.gd")
const Relics = preload("res://run/core_relics.gd")
const Art = preload("res://presentation/demo_art.gd")
const UiKit = preload("res://presentation/ui_kit.gd")

var battle := Battle.new()
var board := Board.new()
var title := Label.new()
var queue_label := Label.new()
var objective_label := Label.new()
var action_buttons: Array[Button] = []
var message := Label.new()
var hover_text := Label.new()
var save_message := Label.new()
var skill_buttons: Array[Button] = []
var backpack_button := Button.new()
var end_button := Button.new()
var back_button := Button.new()
var overlay: Control
var item_buttons: Array[Button] = []
var item_choice := -1
var recipient: OptionButton
var cleanse: OptionButton
var use_button: Button
var item_reason_text: Label
var last_actor: Node
var demo_config: Dictionary
var run_seed := -1
var order_choice := HBoxContainer.new()
var relic_bar := Label.new()


func _ready() -> void:
	add_theme_constant_override("separation", 6)
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Art.GOLD)
	title.add_theme_font_override("font", UiKit.bold_font())
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	add_child(header)
	header.add_child(title)
	queue_label.clip_text = true
	queue_label.add_theme_font_size_override("font_size", 14)
	queue_label.modulate = Art.MUTED
	queue_label.size_flags_horizontal = SIZE_EXPAND_FILL
	queue_label.size_flags_vertical = SIZE_SHRINK_CENTER
	header.add_child(queue_label)
	var context := HBoxContainer.new()
	context.add_theme_constant_override("separation", 16)
	add_child(context)
	objective_label.size_flags_horizontal = SIZE_EXPAND_FILL
	objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_label.modulate = Art.GOOD
	objective_label.add_theme_font_size_override("font_size", 14)
	objective_label.hide()
	context.add_child(objective_label)
	relic_bar.clip_text = true
	relic_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	relic_bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	relic_bar.modulate = Art.MUTED
	context.add_child(relic_bar)
	relic_bar.hide()
	add_child(order_choice)
	order_choice.hide()
	for value: bool in [false, true]:
		var button := Button.new()
		button.text = "交换本轮最先行动的两名队员" if value else "保持本轮顺序"
		button.pressed.connect(func() -> void: battle.confirm_order(value))
		order_choice.add_child(button)
	board.demo_map = demo_config.get("map", "")
	board.demo_spatial = demo_config.get("p5", {})
	add_child(board)

	var commands := HBoxContainer.new()
	add_child(commands)
	for action: int in [Battle.Action.MOVE, Battle.Action.ATTACK, Battle.Action.BRACE]:
		var button := Button.new()
		button.text = ["移动 1", "普攻 2", "戒备 3"][action]
		button.toggle_mode = action != Battle.Action.BRACE
		button.pressed.connect(_select_action.bind(action))
		action_buttons.append(button)
		commands.add_child(button)
	hover_text.clip_text = true
	hover_text.size_flags_horizontal = SIZE_EXPAND_FILL
	hover_text.size_flags_vertical = SIZE_SHRINK_CENTER
	commands.add_child(hover_text)
	message.clip_text = true
	message.modulate = Art.WARNING
	message.size_flags_horizontal = SIZE_EXPAND_FILL
	message.size_flags_vertical = SIZE_SHRINK_CENTER
	commands.add_child(message)
	hover_text.hide()
	var log_button := Button.new()
	log_button.text = "战斗日志"
	log_button.pressed.connect(_show_log)
	commands.add_child(log_button)
	add_child(save_message)
	save_message.hide()

	var actions := HBoxContainer.new()
	add_child(actions)
	for i in 3:
		var button := Button.new()
		button.toggle_mode = true
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 46
		button.pressed.connect(_select_skill.bind(i))
		skill_buttons.append(button)
		actions.add_child(button)
	backpack_button.pressed.connect(_open_backpack)
	backpack_button.custom_minimum_size.y = 46
	actions.add_child(backpack_button)
	end_button.text = "结束回合"
	end_button.theme_type_variation = "PrimaryButton"
	end_button.custom_minimum_size.y = 46
	end_button.pressed.connect(_end_turn)
	actions.add_child(end_button)
	back_button.text = "返回主界面"
	back_button.theme_type_variation = "GhostButton"
	back_button.custom_minimum_size.y = 46
	back_button.pressed.connect(func() -> void: return_requested.emit())
	actions.add_child(back_button)
	add_child(battle)
	board.target_chosen.connect(_target)
	board.preview_changed.connect(func(value: String) -> void:
		hover_text.text = value
		hover_text.visible = not value.is_empty()
		message.visible = value.is_empty())
	board.cancel_requested.connect(_cancel)
	board.feedback.finished.connect(_feedback_finished)
	battle.finished.connect(func(_result: Dictionary) -> void: _start_feedback())


func start(data: Roster, ids: Array, battle_seed: int, saved: Dictionary = {}, members: Array = [],
		encounter: Dictionary = {}, carry: Dictionary = {}) -> String:
	board.battle = battle
	battle.record_feedback = not board.feedback.settings.should_skip()
	var error := battle.setup(board.grid, data, ids, battle_seed, saved, members, encounter, carry, demo_config)
	if not error.is_empty():
		return error
	battle.committed.connect(_committed)
	message.text = "点击当前角色查看移动范围，点击单位查看详情。"
	if not board.feedback.playing and not _start_feedback():
		refresh()
	board.grab_focus()
	return ""


func refresh(current_intents: Variant = null) -> void:
	if board.feedback.playing:
		return
	var actor := battle.active()
	var waiting := battle.waiting_for_order()
	order_choice.visible = waiting
	if actor == null and not waiting:
		return
	var map_name := "盐灯院" if demo_config.is_empty() else board.grid.battlefield_data.display_name
	title.text = "%s  ·  第 %d 轮    %s" % [map_name, battle.round_number,
		"指挥调整顺序" if waiting else "%s  %d/%d AP" % [actor.display_name, actor.ap, maxi(actor.ap, actor.max_ap)]]
	if demo_config.get("kind") == "boss":
		title.text += "  ·  首领阶段 %d" % battle.arena.state.phase
	var upcoming := PackedStringArray()
	for index in range(battle.turn_index, battle.order.size()):
		var unit := battle.actors[battle.order[index]]
		if unit.is_alive():
			upcoming.append(unit.display_name)
	var seed_text := "Seed %d" % battle.seed_value if run_seed < 0 else "冒险 Seed %d" % run_seed
	queue_label.text = seed_text + "    ·    顺序   " + "  →  ".join(upcoming)
	queue_label.tooltip_text = queue_label.text
	if battle.arena != null and battle.arena.spatial != null:
		objective_label.text = battle.arena.spatial.display()
		objective_label.show()
	elif battle.arena != null and battle.arena.fixed_mechanism != null:
		objective_label.text = battle.arena.fixed_mechanism.display()
		objective_label.tooltip_text = battle.arena.map.description
		objective_label.show()
	var intents: Dictionary = battle.visible_intents() if current_intents == null else current_intents
	board.intents.clear()
	for unit in battle.enemy_units:
		if unit.is_alive():
			board.intents[unit.name] = battle.intent_view(unit, String(intents.get(unit.name, "")))
	for action: int in action_buttons.size():
		var button := action_buttons[action]
		button.disabled = overlay != null or waiting or (action == Battle.Action.BRACE and
			not battle.action_reason(Battle.Action.BRACE, actor.hex_coordinate).is_empty())
		button.set_pressed_no_signal(board.action_mode == action)
	_refresh_relics()
	for i in 3:
		var skill := battle.skill_for(i)
		var button := skill_buttons[i]
		if waiting or skill == null:
			button.text = "QWE"[i] + "  未装备"
			button.icon = null
			button.disabled = true
			button.focus_mode = Control.FOCUS_NONE
			continue
		var reason := battle.skill_reason(i)
		var cooldown: int = int(actor.skill_cooldowns.get(skill.id, 0))
		button.text = "%s  %s  %d AP%s" % ["QWE"[i], battle.roster.title(skill.id), skill.ap_cost, "  冷却%d" % cooldown if cooldown > 0 else ""]
		button.icon = Art.icon(skill.id)
		button.disabled = not reason.is_empty() or overlay != null
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		button.tooltip_text = battle.roster.skill_detail(skill.id) + ("\n" + reason if not reason.is_empty() else "")
		if skill.id == "mend":
			button.tooltip_text += "\n冷静加成 · 压力 ≤34 时治疗 +1。"
		button.set_pressed_no_signal(board.selected_slot == i)
	backpack_button.text = "背包 B  %d/9" % battle.backpack.filter(func(slot: Dictionary) -> bool: return not slot.is_empty()).size()
	backpack_button.icon = Art.icon("start")
	end_button.disabled = overlay != null or waiting
	back_button.disabled = overlay != null
	backpack_button.disabled = overlay != null or waiting
	board.refresh(last_actor != actor)
	last_actor = actor
	if waiting:
		order_choice.get_child(0).grab_focus()


func _inspect(unit: Node) -> void:
	var detail := PackedStringArray([
		"生命 %d/%d · 行动 %d/%d AP" % [unit.hp, unit.max_hp, unit.ap, unit.max_ap],
		"攻击 %d · 法术 %d · 射程 %d · 移动 %d" %
			[unit.attack_power, unit.spell_power, unit.attack_range, unit.move_range_per_ap],
		"敏捷 %d · 沉着 %d" % [unit.agility, unit.composure],
		unit.statuses.description(),
	])
	if board.intents.has(unit.name):
		detail.append("下一步 · " + board.intents[unit.name].text)
	elif not unit.enemy:
		detail.append("压力 %d/%d" % [unit.stress, unit.max_stress])
		if not unit.resolve_id.is_empty():
			detail.append(unit.resolve_label() + " · " + unit.resolve_rule())
	if battle.special != null:
		var extra := battle.special.summary(unit)
		if not extra.is_empty():
			detail.append(extra)
	if unit.enemy and battle.arena != null and battle.arena.ecology != null:
		var spec := battle.arena.ecology.Ecology.enemy(unit.template_id)
		if spec.has("counter"):
			detail.append(spec.counter)
	_show_info(unit.display_name, "\n".join(detail))


func _show_log() -> void:
	if board.feedback.playing:
		return
	if overlay == null:
		_show_info("战斗日志", "\n".join(battle.log_lines) if not battle.log_lines.is_empty() else "本场暂无记录。")


func _show_info(heading: String, detail: String) -> void:
	board.suspended = true
	board.tooltip_text = ""
	board.focus_mode = Control.FOCUS_NONE
	var center := CenterContainer.new()
	overlay = center
	overlay.z_index = 550
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	center.add_child(panel)
	var style := UiKit.flat(UiKit.PANEL, UiKit.GOLD, 0, 0)
	style.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = minf(440, board.size.x - 70)
	column.add_theme_constant_override("separation", 9)
	panel.add_child(column)
	UiKit.heading(column, heading, UiKit.TYPE_H3)
	var label := UiKit.label(column, detail, UiKit.TYPE_SMALL)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(_close_backpack)
	column.add_child(close)
	board.add_child(overlay)
	overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	close.grab_focus()
	refresh()


func _refresh_relics() -> void:
	var names := PackedStringArray()
	var rules := PackedStringArray()
	for relic: Dictionary in demo_config.get("relics", []):
		var definition := Relics.definition(relic.id)
		var disabled: bool = relic.disabled
		if not String(relic.owner).is_empty():
			disabled = disabled or not battle.player_units.any(func(unit: Node) -> bool:
				return unit.is_alive() and unit.get_meta("persistent_dog_id", "") == relic.owner)
		names.append(definition[0] + ("（失效）" if disabled else ""))
		rules.append(definition[0] + "  " + definition[5])
	relic_bar.visible = not names.is_empty()
	relic_bar.text = "遗物  " + "  ·  ".join(names)
	relic_bar.tooltip_text = "\n".join(rules)
	relic_bar.mouse_filter = MOUSE_FILTER_STOP


func _committed() -> void:
	board.selected_slot = -1
	board.action_mode = -1
	board.skill_target = Battle.INVALID_HEX
	board.tooltip_text = ""
	var snapshot := battle.snapshot()
	progress_changed.emit(snapshot)
	if not _start_feedback():
		refresh(snapshot.intents)


func _start_feedback() -> bool:
	if board.feedback.playing or not board.play_feedback():
		return false
	for button in action_buttons + skill_buttons + [end_button, backpack_button, back_button]:
		button.disabled = true
	order_choice.hide()
	title.text = "结算行动  ·  第 %d 轮" % battle.round_number
	return true


func _feedback_finished() -> void:
	if _start_feedback():
		return
	refresh()
	if not battle.waiting_for_order() and battle.outcome.is_empty():
		board.grab_focus()
	playback_finished.emit()


func _target(at: Vector2i) -> void:
	if board.feedback.playing or overlay != null or battle.active() == null:
		return
	var error: String
	if board.selected_slot >= 0:
		if battle.needs_destination(board.selected_slot):
			if board.skill_target != Battle.INVALID_HEX:
				error = battle.cast(board.selected_slot, board.skill_target, at)
			elif not battle.skill_targets(board.selected_slot, at).is_empty():
				board.skill_target = at
				message.text = "请选择高亮的移动落点。"
				refresh()
				return
			else:
				error = "请选择合法技能目标。"
		else:
			error = battle.cast(board.selected_slot, at)
	else:
		var unit := battle.unit_at(at)
		if unit == battle.active():
			_select_action(Battle.Action.MOVE)
			return
		if unit != null and (not unit.enemy or board.action_mode != Battle.Action.ATTACK):
			_inspect(unit)
			return
		if board.action_mode < 0:
			return
		error = battle.act(board.action_mode, at)
	message.text = error
	if not error.is_empty():
		hover_text.hide()
		message.show()


func _select_action(action: int) -> void:
	if board.feedback.playing or overlay != null or battle.active() == null:
		return
	board.selected_slot = -1
	board.skill_target = Battle.INVALID_HEX
	if action == Battle.Action.BRACE:
		message.text = battle.act(action, battle.active().hex_coordinate)
	else:
		board.action_mode = action
		message.text = "点击绿色格移动。" if action == Battle.Action.MOVE else "点击敌人或可破坏物件普攻。"
	board.grab_focus()
	refresh()


func _select_skill(index: int) -> void:
	if board.feedback.playing:
		return
	var reason := battle.skill_reason(index)
	if overlay != null or not reason.is_empty():
		message.text = reason
		return
	board.selected_slot = -1 if board.selected_slot == index else index
	board.skill_target = Battle.INVALID_HEX
	board.action_mode = -1
	message.text = "选择技能目标，Esc 或右键取消。" if board.selected_slot >= 0 else ""
	board.grab_focus()
	refresh()


func _end_turn() -> void:
	if overlay == null and not board.feedback.playing:
		message.text = ""
		battle.end_turn()
		if not board.feedback.playing and not battle.waiting_for_order():
			board.grab_focus()


func _cancel() -> void:
	if board.feedback.playing:
		return
	if overlay != null:
		_close_backpack()
	elif board.selected_slot >= 0 or board.action_mode >= 0:
		board.selected_slot = -1
		board.action_mode = -1
		board.skill_target = Battle.INVALID_HEX
		message.text = ""
		refresh()
	else:
		return_requested.emit()


func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if board.feedback.playing:
		get_viewport().set_input_as_handled()
		return
	if battle.active() == null:
		return
	var handled := true
	if event.keycode == KEY_ESCAPE:
		_cancel()
	elif event.keycode == KEY_B:
		if overlay != null: _close_backpack()
		else: _open_backpack()
	elif overlay == null:
		match event.keycode:
			KEY_Q, KEY_W, KEY_E:
				_select_skill([KEY_Q, KEY_W, KEY_E].find(event.keycode))
			KEY_1, KEY_2, KEY_3:
				_select_action(event.keycode - KEY_1)
			KEY_SPACE:
				if board.has_focus():
					_end_turn()
				else:
					handled = false
			_: handled = false
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _open_backpack() -> void:
	if board.feedback.playing or overlay != null:
		return
	board.suspended = true
	board.focus_mode = Control.FOCUS_NONE
	board.selected_slot = -1
	board.action_mode = -1
	board.skill_target = Battle.INVALID_HEX
	item_choice = -1
	overlay = PanelContainer.new()
	overlay.z_index = 550
	recipient = OptionButton.new()
	cleanse = OptionButton.new()
	use_button = Button.new()
	item_reason_text = Label.new()
	overlay.set_anchors_and_offsets_preset(PRESET_CENTER)
	overlay.custom_minimum_size = Vector2(398, 300)
	var style := UiKit.flat(UiKit.PANEL, UiKit.GOLD, 0, 0)
	style.set_content_margin_all(14)
	overlay.add_theme_stylebox_override("panel", style)
	# The overlay is a child of the board, leaving the HUD and route independent.
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	overlay.add_child(layout)
	var name_label := Label.new()
	name_label.text = "背包  ·  使用道具消耗 1 AP"
	name_label.add_theme_font_size_override("font_size", UiKit.TYPE_H3)
	name_label.add_theme_font_override("font", UiKit.bold_font())
	layout.add_child(name_label)
	var slots := GridContainer.new()
	slots.columns = 3
	layout.add_child(slots)
	for i in battle.backpack.size():
		var item: Dictionary = battle.backpack[i]
		var button := Button.new()
		button.text = "空" if item.is_empty() else "%s %d/%d" % [Loot.item_name(item.id), item.count, Loot.stack_limit(item.id)]
		if not item.is_empty():
			button.icon = Art.icon(item.id)
			button.tooltip_text = Loot.item_description(item.id, int(battle.special.rules.healing_floor) if battle.special != null else 2)
		button.disabled = item.is_empty()
		button.focus_mode = Control.FOCUS_NONE if button.disabled else Control.FOCUS_ALL
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(120, 34)
		button.pressed.connect(_choose_item.bind(i))
		item_buttons.append(button)
		slots.add_child(button)
	for unit in battle.player_units:
		if unit.is_alive():
			recipient.add_item(unit.display_name, unit.stable_order)
	recipient.select(0)
	recipient.item_selected.connect(func(_index: int) -> void: _refresh_item())
	layout.add_child(recipient)
	for id: String in Battle.CLEANSE:
		cleanse.add_item(Status.CORE_DEFINITIONS[id])
	cleanse.select(0)
	cleanse.item_selected.connect(func(_index: int) -> void: _refresh_item())
	layout.add_child(cleanse)
	cleanse.hide()
	item_reason_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(item_reason_text)
	use_button.text = "确认使用"
	use_button.pressed.connect(_use_item)
	layout.add_child(use_button)
	var close := Button.new()
	close.text = "关闭背包"
	close.pressed.connect(_close_backpack)
	layout.add_child(close)
	board.add_child(overlay)
	overlay.reset_size()
	overlay.position = (board.size - overlay.size) / 2.0
	_refresh_item()
	for button: Button in item_buttons:
		if not button.disabled:
			button.grab_focus()
			refresh()
			return
	close.grab_focus()
	refresh()


func _choose_item(index: int) -> void:
	item_choice = index
	for i in item_buttons.size():
		item_buttons[i].set_pressed_no_signal(i == index)
	cleanse.visible = battle.backpack[index].id == "cleanser"
	_refresh_item()


func _refresh_item() -> void:
	var target = battle.player_units[recipient.get_selected_id()]
	var reason := battle.item_reason(item_choice, target, Battle.CLEANSE[cleanse.selected]) if item_choice >= 0 else "选择一格道具。"
	item_reason_text.text = reason if not reason.is_empty() else "对%s使用，扣除 1 AP 和一份物品。" % target.display_name
	use_button.disabled = not reason.is_empty()
	use_button.focus_mode = Control.FOCUS_NONE if use_button.disabled else Control.FOCUS_ALL


func _use_item() -> void:
	var target = battle.player_units[recipient.get_selected_id()]
	var reason := battle.use_item(item_choice, target, Battle.CLEANSE[cleanse.selected])
	if reason.is_empty():
		_close_backpack()
	else:
		item_reason_text.text = reason


func _close_backpack() -> void:
	if overlay == null:
		return
	overlay.hide()
	overlay.queue_free()
	overlay = null
	item_buttons.clear()
	board.suspended = false
	board.focus_mode = Control.FOCUS_ALL
	board.grab_focus()
	refresh()

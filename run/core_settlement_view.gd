extends VBoxContainer

signal action_requested(action: String, args: Dictionary)

const RelicChoice = preload("res://run/core_relic_choice_view.gd")
const Loot = preload("res://run/core_loot.gd")
const Catalog = preload("res://run/core_demo_catalog.gd")
const Relics = preload("res://run/core_relics.gd")
const Progression = preload("res://run/core_progression.gd")
const Adventure = preload("res://run/core_adventure.gd")
const Status = preload("res://run/core_status.gd")
const Art = preload("res://presentation/demo_art.gd")
const UiKit = preload("res://presentation/ui_kit.gd")
const GOOD := Art.GOOD
const MUTED := Art.MUTED
const WARN := Art.WARNING

var state: Dictionary
var settlement: Dictionary
var result: Dictionary
var body: HBoxContainer
var footer: HBoxContainer
var notice: Label
var focus_button: Button
var relic_choice: RelicChoice


func render(saved: Dictionary, selected_reward: String = "", needs_save: bool = false) -> void:
	state = saved.duplicate(true)
	settlement = state.settlement
	result = settlement.result
	add_theme_constant_override("separation", 10)
	var victory: bool = result.outcome == "victory"
	if settlement.step == "rewards" and not needs_save:
		for reward: Dictionary in settlement.rewards:
			if reward.kind == "relic" and reward.state == "pending":
				relic_choice = RelicChoice.new()
				add_child(relic_choice)
				relic_choice.chosen.connect(func(id: String, target: int) -> void:
					_send("claim", {"id": reward.id, "relic": id, "target": target}))
				relic_choice.render(state, reward.options)
				return
	var headings := {"result": "战斗胜利" if victory else "队伍战败", "rewards": "战后奖励",
		"complete": "结算完成" if victory else "战败结算完成",
		"adventure": "返回冒险"}
	var header := _label(self, headings[settlement.step], 30, GOOD if victory else WARN)
	header.name = "SettlementHeading"
	_label(self, "%s（%s）  ·  第 %d 场战斗  ·  Seed %d  ·  残响 %d" %
		[_map_name(), result.map_id, state.run.index, state.run.seed, state.run.echoes], 15, MUTED)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	add_child(scroll)
	body = HBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	scroll.add_child(body)
	notice = _label(self, "", 15, WARN)
	notice.hide()
	footer = HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	add_child(footer)
	match settlement.step:
		"result": _overview(victory, needs_save)
		"rewards": _rewards(selected_reward)
		"complete", "adventure": _summary()
	if not needs_save and victory:
		_button(footer, "返回主界面", _send.bind("home"))
	if is_instance_valid(focus_button):
		focus_button.grab_focus()


func display_error(error: String) -> void:
	if relic_choice != null:
		relic_choice.display_error(error)
		return
	notice.text = error
	notice.visible = not error.is_empty()


func _map_name() -> String:
	if state.run.has("demo"):
		return Catalog.map_name(result.map_id)
	return Loot.CRATE_DROPS.get(result.map_id, {}).get("name", result.map_id)


func _overview(victory: bool, needs_save: bool) -> void:
	var left := _panel("参战队伍")
	_team(left, false)
	var right := _panel("本场战况")
	_label(right, "第 %d 轮结束  ·  %d 名存活  ·  %d 名阵亡" %
		[result.rounds, result.alive.size(), result.fallen.size()], 16, MUTED)
	_label(right, "敌方  " + "、".join(result.enemies.map(func(unit: Dictionary) -> String: return unit.name)))
	if not victory:
		_label(right, "全队倒下，本次冒险结束。", 20, WARN)
		_label(right, "参战小狗永久死亡。背包与本局残响清空。")
	if result.legacy_terminal:
		_label(right, "这场战斗结束于结算系统接入前，可查看胜负与角色状态。", 16, MUTED)
	if not result.sources.is_empty():
		_label(right, "已触发来源", 17)
		for source: Dictionary in result.sources:
			_label(right, "%s  ·  %s" % [source.label, source.condition], 15, MUTED)
	if victory and not settlement.rewards.is_empty():
		_label(right, "可领取  " + "、".join(settlement.rewards.map(_reward_name)), 17, GOOD)
	if needs_save:
		focus_button = _button(footer, "重试保存结算", _send.bind("retry"))
	elif victory:
		focus_button = _button(footer, "查看并选择奖励", _send.bind("rewards"))
	else:
		focus_button = _button(footer, "查看冒险结算" if state.run.has("demo") else "返回主界面", _send.bind("complete"))


func _team(parent: VBoxContainer, after: bool) -> void:
	var details := Label.new()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for member: Dictionary in result.players:
		var row: Dictionary = state.units[int(member.slot)] if after else member
		var suffix := "存活" if row.hp > 0 else "永久死亡"
		_button(parent, "%s  ·  %s  ·  %d/%d HP" % [member.name, suffix, row.hp, member.max_hp],
			_show_member.bind(details, member, row, after))
	parent.add_child(details)
	if not result.players.is_empty():
		var first: Dictionary = result.players[0]
		_show_member(details, first, state.units[int(first.slot)] if after else first, after)


func _show_member(label: Label, member: Dictionary, row: Dictionary, after: bool) -> void:
	var before: Variant = member.hp if after else member.hp_before
	var hp := "%d / %d HP" % [row.hp, member.max_hp]
	if before != null:
		hp = "%d → %s" % [before, hp]
	var status := Status.new()
	status.entries = row.statuses
	status.own_turns_started = int(row.turns)
	label.text = "%s\n生命  %s    压力  %d/200\n伤势  %s\n%s" % [
		member.name, hp, row.stress, "流血" if status.has("bleeding") else "无", status.description(),
	]


func _rewards(preferred: String) -> void:
	var left := _panel("已触发的奖励")
	var right := _panel("奖励详情")
	var detail := VBoxContainer.new()
	detail.add_theme_constant_override("separation", 8)
	right.add_child(detail)
	var waiting := false
	var selected: Dictionary = {}
	var group := ButtonGroup.new()
	for reward: Dictionary in settlement.rewards:
		waiting = waiting or reward.state == "pending"
		var button := _button(left, "%s  ·  %s" % [_reward_name(reward), _reward_status(reward)],
			_reward_detail.bind(detail, reward))
		button.icon = Art.icon("shop" if reward.kind == "echoes" else reward.get("item", "book"))
		button.toggle_mode = true
		button.button_group = group
		if selected.is_empty() or reward.id == preferred:
			focus_button = button
			selected = reward
	if selected.is_empty():
		_label(left, "本场没有待领奖励。", 16, MUTED)
	else:
		focus_button.set_pressed_no_signal(true)
		_reward_detail(detail, selected)
	var next := _button(footer, "返回路线" if state.run.has("demo") else "继续冒险", _send.bind("adventure"))
	_enable(next, not waiting)
	if not waiting:
		focus_button = next


func _reward_detail(detail: VBoxContainer, reward: Dictionary) -> void:
	for child: Node in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	var source := {}
	for candidate: Dictionary in result.sources:
		if candidate.id == reward.source:
			source = candidate
			break
	_label(detail, _reward_name(reward), 22, GOOD)
	_label(detail, "%s  ·  %s" % [source.label, source.condition], 16, MUTED)
	if reward.kind in ["relic", "lesson"]:
		_demo_reward(detail, reward)
		return
	var text := "加入本次冒险的残响余额。" if reward.kind == "echoes" else Loot.item_description(reward.item)
	_label(detail, text)
	if reward.state != "pending":
		_label(detail, _reward_status(reward), 16, GOOD)
		return
	var replacement := OptionButton.new()
	if reward.kind != "echoes" and Loot.available_slot(state.backpack, reward.item) < 0:
		_label(detail, "背包已满。可替换一格，或放弃本件物品。", 16, WARN)
		replacement.add_item("选择要替换的格", 0)
		var index := 0
		for slot: Dictionary in state.backpack:
			index += 1
			replacement.add_item("第 %d 格  %s ×%d" % [index, Loot.item_name(slot.id), slot.count], index)
		detail.add_child(replacement)
	else:
		replacement.free()
		replacement = null
	var claim := _button(detail, "确认领取", func() -> void:
		_send("claim", {"id": reward.id, "replace": replacement.get_selected_id() - 1 if replacement != null else -1}))
	if replacement != null:
		_enable(claim, false)
		replacement.item_selected.connect(func(index: int) -> void: _enable(claim, index > 0))
	if reward.kind != "echoes":
		_button(detail, "放弃此物品", _send.bind("discard", {"id": reward.id}))
		_backpack(detail)


func _demo_reward(detail: VBoxContainer, reward: Dictionary) -> void:
	if reward.kind == "relic":
		var row := Relics.definition(reward.item)
		_label(detail, row[5], 16, MUTED)
	if reward.state != "pending":
		_label(detail, _reward_status(reward), 16, GOOD)
		return
	if reward.kind == "relic":
		return
	_label(detail, "可替换普通犬的 W 或 E 槽。已学过的槽位保持原样。", 16, MUTED)
	var member := OptionButton.new()
	for row: Dictionary in result.players:
		if row.hp > 0:
			member.add_item(row.name, int(row.slot))
	detail.add_child(member)
	var position := OptionButton.new()
	position.add_item("技能槽 W", 1)
	position.add_item("技能槽 E", 2)
	detail.add_child(position)
	var options := OptionButton.new()
	detail.add_child(options)
	var confirm := _button(detail, "确认学习", func() -> void:
		_send("claim", {"id": reward.id, "target": member.get_selected_id(), "slot": position.get_selected_id(),
			"skill": options.get_selected_metadata()}))
	var update := func(_index: int = 0) -> void:
		options.clear()
		var pool: Array = Adventure.node(state).lesson
		for id: String in Progression.offers(state, pool, "boss", member.get_selected_id(), position.get_selected_id()):
			options.add_item(Progression.skill(id).display_name)
			options.set_item_metadata(options.item_count - 1, id)
		_enable(confirm, options.item_count > 0)
	member.item_selected.connect(update)
	position.item_selected.connect(update)
	update.call()
	_button(detail, "跳过首领课程", _send.bind("discard", {"id": reward.id}))


func _summary() -> void:
	var left := _panel("当前队伍")
	_team(left, true)
	var right := _panel("结算记录")
	for reward: Dictionary in settlement.rewards:
		_label(right, "%s  ·  %s" % [_reward_name(reward), _reward_status(reward)], 16, MUTED)
	if not settlement.recovery.is_empty():
		for line: String in settlement.recovery.summary:
			_label(right, line)
	_backpack(right)
	match settlement.step:
		"complete":
			if result.outcome == "victory":
				focus_button = _button(footer, "返回路线" if state.run.has("demo") else "继续冒险", _send.bind("adventure"))
			else:
				_label(right, "本次冒险已结束。背包与残响已清空。", 16, WARN)
				focus_button = _button(footer, "返回主界面", _send.bind("home"))
		"adventure":
			_label(right, "下一场战斗  ·  %s" % _map_name(), 16, MUTED)
			focus_button = _button(footer, "进入下一场战斗", _send.bind("next"))


func _backpack(parent: VBoxContainer) -> void:
	var contents := Label.new()
	contents.hide()
	contents.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var slots := PackedStringArray()
	var used := 0
	for slot: Dictionary in state.backpack:
		var title := "空"
		if not slot.is_empty():
			used += 1
			title = "%s ×%d" % [Loot.item_name(slot.id), slot.count]
		slots.append("%d  %s" % [slots.size() + 1, title])
	contents.text = "%s\n%s\n%s" % ["    ".join(slots.slice(0, 3)), "    ".join(slots.slice(3, 6)), "    ".join(slots.slice(6))]
	_button(parent, "查看背包  %d/9" % used, func() -> void: contents.visible = not contents.visible)
	parent.add_child(contents)


func _reward_name(reward: Dictionary) -> String:
	if reward.kind == "relic":
		return "遗物二选一" if reward.state == "pending" else Relics.definition(reward.item)[0]
	if reward.kind == "lesson":
		return "首领免费课程"
	return "残响 +%d" % reward.amount if reward.kind == "echoes" else "%s ×%d" % [Loot.item_name(reward.item), reward.amount]


func _reward_status(reward: Dictionary) -> String:
	return {"pending": "待领取", "claimed": "已领取", "discarded": "已放弃"}[reward.state]


func _panel(title: String) -> VBoxContainer:
	var column := UiKit.card(body, 16)
	UiKit.heading(column, title, 21)
	UiKit.rule(column, Color("4a3a35"))
	return column


func _label(parent: Control, value: String, font_size: int = 16, tint: Color = Art.CREAM) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	label.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.04, 0.5))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	parent.add_child(label)
	return label


func _button(parent: Control, value: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(150, UiKit.CONTROL_HEIGHT) if parent == footer else Vector2(0, 40)
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _enable(button: Button, enabled: bool) -> void:
	button.disabled = not enabled
	button.focus_mode = FOCUS_ALL if enabled else FOCUS_NONE


func _send(action: String, args: Dictionary = {}) -> void:
	action_requested.emit(action, args)

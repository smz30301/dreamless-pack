extends Control

signal continue_requested
signal finish_requested
signal secret_requested

var title_label: Label
var details: RichTextLabel
var scroll: ScrollContainer
var continue_button: Button
var finish_button: Button
var secret_button: Button
var snapshot: Dictionary = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("0c111b")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge: String in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + edge, 24)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	margin.add_child(column)
	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 28)
	column.add_child(title_label)
	var hint := Label.new()
	hint.text = "章节之间保留队伍、生命、压力、饥饿、技能、牌库与资源。此处不领取永久奖励。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	details = RichTextLabel.new()
	details.fit_content = true
	details.scroll_active = false
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(details)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	continue_button = _button(actions, "继续下一章")
	finish_button = _button(actions, "结束冒险 · 标准胜利")
	secret_button = _button(actions, "进入隐藏第四章")
	continue_button.pressed.connect(func() -> void: continue_requested.emit())
	finish_button.pressed.connect(func() -> void: finish_requested.emit())
	secret_button.pressed.connect(func() -> void: secret_requested.emit())
	hide()


func present(state: RefCounted) -> void:
	snapshot = state.campaign.export_data()
	var chapter: int = state.campaign.current_chapter
	var clear: Dictionary = state.campaign.current().clear_record
	title_label.text = "第 %d 章完成" % chapter
	var lines := PackedStringArray(["本章路线：" + " → ".join(clear.get("route", [])),
		"本章战斗 %d · 精英 %d · Boss 已击败" % [clear.get("battle_count", 0), clear.get("elite_count", 0)]])
	var entry: Dictionary = clear.get("entry_snapshot", {}).get("supply_state", {})
	lines.append("食物 %d → %d · 货币 %d → %d" % [entry.get("food", 0), state.supply.food, entry.get("currency", 0), state.supply.currency])
	lines.append("共享牌库 %d 张 · 已完成章节 %s" % [state.run_deck_state.card_definition_ids.size(), str(state.campaign.completed_chapters)])
	lines.append("\n队伍档案（本局实际状态）")
	for member: RefCounted in state.party_members:
		var status: String = "离队" if member.departure_reason == "DISMISSED" else ("存活在队" if member.is_alive and member.is_active else "阵亡")
		lines.append("%s · %s · %s · 生命 %d/%d · 压力 %d · 饥饿 %d\n技能 %s · Trait %s" % [member.run_member_id, member.display_name, status, member.current_hp, member.stats_snapshot.max_hp, member.current_stress, member.hunger, str(member.active_skill_ids), member.trait_id])
	lines.append("\n隐藏线索 %d/3：在事件中调查遗迹，承担压力代价后记录。" % state.campaign.clues.size())
	if state.run_phase == state.CampaignPhase.SECRET_CHOICE:
		title_label.text += " · 隐藏路线已发现"
		lines.append("\n可现在结束并取得标准胜利，也可保留当前伤势与资源继续隐藏第四章。隐藏章包含更强敌人与Boss；中途失败按失败结算，前三章完成记录仍保留。")
	lines.append("\n章节切换及下一章首房间免口粮；章内推进正常配粮，不自动治疗或复活。")
	details.text = "\n\n".join(lines)
	continue_button.visible = chapter < 3
	finish_button.visible = chapter == 3
	secret_button.visible = state.run_phase == state.CampaignPhase.SECRET_CHOICE
	scroll.scroll_vertical = 0
	show()
	(continue_button if continue_button.visible else finish_button).grab_focus()


func _button(parent: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(220, 48)
	parent.add_child(button)
	return button

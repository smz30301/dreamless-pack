extends "res://run/run_node_ui.gd"

const Skills = preload("res://skills/skill_catalog.gd")
signal reselect_member_requested()
var opportunity_context: Dictionary = {}
var reselect_button: Button


func _ready() -> void:
	super._ready()
	reselect_button = _button(cancel_button.get_parent(), "重新选择队员")
	cancel_button.get_parent().move_child(reselect_button, cancel_button.get_index())
	reselect_button.pressed.connect(func() -> void:
		if _can_dispatch(reselect_button): reselect_member_requested.emit())
	reselect_button.hide()


func show_offer(plan: Dictionary, living_count: int, allow_replacement: bool = false) -> void:
	reselect_button.hide()
	skip_button.text = "放弃招募"
	var choices: Array[Dictionary] = []
	for candidate: Dictionary in plan.get("candidates", []):
		var stats: Dictionary = candidate.stats_snapshot
		var names := PackedStringArray()
		var full := PackedStringArray()
		for id: String in candidate.active_skill_ids:
			var skill := Skills.get_skill(id)
			names.append(skill.display_name)
			full.append("%s · AP%d · 距离%d\n%s" % [skill.display_name, skill.ap_cost, skill.range, preload("res://combat/combat_scaling_calculator.gd").description_text(skill, self)])
		var trait_definition := Traits.get_trait(candidate.trait_id)
		var text := "HP %d · 攻击 %d · 敏捷 %d\n法术 %s · 镇定 %s\n\n%s\n%s\n\n特质：%s\n%s" % [stats.max_hp, stats.attack_power, stats.agility, preload("res://meta/persistent_dog_view.gd").hidden_value(candidate, "spell_power", stats.spell_power), preload("res://meta/persistent_dog_view.gd").hidden_value(candidate, "composure", stats.composure), names[0], names[1], trait_definition.display_name, candidate.get("build_description", "")]
		var definition := preload("res://characters/normal_character_catalog.gd").get_character(candidate.template_id)
		var details := text + "\n\n行动点%d · 移动%d · 普攻距离%d\n\n%s\n\n%s：%s" % [definition.max_ap, definition.move_range, definition.attack_range, "\n\n".join(full), trait_definition.display_name, trait_definition.description]
		choices.append({"id": candidate.candidate_id, "title": candidate.display_name, "description": text, "tooltip": details, "disabled": living_count >= 4 and not allow_replacement})
	show_choices("招募新成员", "从%d名候选中选择旅伴 · 当前队伍 %d / 4 · 候选已锁定" % [plan.get("candidates", []).size(), living_count], choices)
	for button: Button in choice_buttons: button.custom_minimum_size.y = 300
	if living_count >= 4 and allow_replacement:
		_hint.text = "队伍已满 · 仍可查看候选 · 选新人后选择离队成员，最终确认才生效。"
	elif living_count >= 4:
		_hint.text = "当前队伍已满。"
		change_label.text = "当前队伍已满。\n可跳过此节点，继续本次冒险。"
		change_label.show()
	elif not String(plan.get("error", "")).is_empty():
		change_label.text = plan.error
		change_label.show()

	_show_context()

func show_pending(candidate: Dictionary) -> void:
	reselect_button.hide()
	show_confirmation("招募这只小狗？\n\n%s\n%s\n\n确认后加入本次队伍，下一场战斗登场。" % [candidate.display_name, candidate.get("build_description", "")], candidate.candidate_id)
	confirm_button.text = "确认招募"
	cancel_button.text = "返回候选"
	_hint.text = "尚未入队；取消返回相同候选。"

	_show_context()

func show_dismissal_selection(candidate: Dictionary, members: Array) -> void:
	reselect_button.hide()
	var rows: Array[Dictionary] = []
	for member: RefCounted in members:
		rows.append({"id": member.run_member_id, "title": "%s\nHP %d · 压力 %d · 饥饿 %d" % [member.display_name, member.current_hp, member.current_stress, member.hunger]})
	show_choices("选择离队成员", "四名当前队员 · 点击成员进入对比，尚未离队。", [], rows)
	change_label.text = "新候选：" + candidate.display_name + "\n" + _build_text(candidate) + "\n\n选择一名队员进行对比。"
	change_label.show()
	cancel_button.show()
	cancel_button.text = "返回候选"
	cancel_button.disabled = false

	_show_context()

func show_replacement(candidate: Dictionary, old: RefCounted) -> void:
	show_choices("满队招募 · 新旧成员对比", "当前 4 / 4 · 最终确认前，成员、牌库、资源和候选均不改变。", [
		{"id": "old", "title": "离队：" + old.display_name, "description": _build_text(old.export_data()), "disabled": true},
		{"id": "new", "title": "加入：" + candidate.display_name, "description": _build_text(candidate), "disabled": true},
	])
	show_confirmation("确定让这只小狗离队，并招募新成员吗？\n离队成员将失踪，必须在后续冒险中找到原个体才能回犬舍。" if not old.persistent_dog_id.is_empty() else "确定让这只小狗离队，并招募新成员吗？\n离队成员将永久离开本次冒险，无法撤销。")
	_choices.show()
	_members.hide()
	confirm_button.text = "确认替换"
	cancel_button.text = "返回候选"
	_hint.text = "确认后队伍仍为四人；共享牌库保留。"
	reselect_button.show()
	reselect_button.disabled = false
	for button: Button in choice_buttons: button.custom_minimum_size.y = 228

	_show_context()

func _build_text(data: Dictionary) -> String:
	var names := PackedStringArray()
	for id: String in data.active_skill_ids:
		if not id.is_empty(): names.append(Skills.get_skill(id).display_name)
	var trait_definition := Traits.get_trait(String(data.get("trait_id", "")))
	var stats: Dictionary = data.stats_snapshot
	var definition := preload("res://characters/normal_character_catalog.gd").get_character(data.template_id)
	return "犬种：%s\nHP %d/%d · 压力 %d · 饥饿 %d\n攻击 %d · 敏捷 %d · 法术 %s · 镇定 %s\n技能：%s\n特质：%s\n%s" % [definition.display_name, int(data.get("current_hp", stats.max_hp)), stats.max_hp, int(data.get("current_stress", 0)), int(data.get("hunger", 0)), stats.attack_power, stats.agility, preload("res://meta/persistent_dog_view.gd").hidden_value(data, "spell_power", stats.spell_power), preload("res://meta/persistent_dog_view.gd").hidden_value(data, "composure", stats.composure), "、".join(names), trait_definition.display_name if trait_definition != null else "无", data.get("build_description", "")]


func show_recruit_change(change: Dictionary) -> void:
	reselect_button.hide()
	if change.get("type", "") == "SKIP":
		show_change("跳过招募 · 队伍保持不变。")
	elif change.get("type", "") == "REPLACE":
		show_change("%s 离队 DISMISSED（保留历史，不计阵亡）\n%s 加入队伍\n当前存活 %d / 4 · 下一场战斗登场 · 共享牌库保留。" % [change.dismissed_member.display_name, change.candidate.display_name, change.living_count_after])
	else:
		show_change("%s 加入队伍\n当前存活 %d / 4 · 下一场战斗登场。" % [change.candidate.display_name, change.living_count_after], change.candidate_id, true)

	_show_context()


func _show_context() -> void:
	if opportunity_context.is_empty(): return
	title_label.text = opportunity_context.title
	_hint.text += "\n" + String(opportunity_context.description)
	if not opportunity_context.affordable:
		confirm_button.disabled = true
		_hint.text += "\n当前资源不足，可返回或放弃。"
	if confirm_button.text == "确认招募": confirm_button.text = "确认同行"
	if skip_button.text == "放弃招募": skip_button.text = "放弃同行"

extends "res://run/run_node_ui.gd"


func show_event(state: RefCounted, model: RefCounted) -> void:
	var plan: Dictionary = model.get_offer()
	var rows: Array[Dictionary] = []
	for member: RefCounted in state.living_members():
		var trait_label: String = " · 有特质" if state.uses_integration_adventure() and not member.trait_id.is_empty() else ""
		rows.append({"id": member.run_member_id, "title": "%s · HP %d/%d%s" % [member.display_name, member.current_hp, member.stats_snapshot.max_hp, trait_label]})
	var choices: Array[Dictionary] = []
	for choice: Dictionary in plan.get("choices", []):
		choices.append({"id": choice.id, "title": choice.title, "description": choice.description, "disabled": not model.choice_available(choice)})
	var hint := "\n食物 %d · 货币 %d。个体选项需选择符合条件的队员。" % [state.supply.food, state.supply.currency] if state.uses_integration_adventure() else "\n事件已锁定；治疗选项需先选择一名有伤势的队员。"
	show_choices(plan.title, plan.description + hint, choices, rows, model.recipient_id)
	skip_button.text = "安全离开"


func show_event_result(change: Dictionary) -> void:
	var lines := PackedStringArray(["%s · %s" % [change.event_title, change.choice_title],
		"食物 %d → %d · 货币 %d → %d" % [change.food_before, change.food_after, change.currency_before, change.currency_after]])
	for member: Dictionary in change.member_changes:
		lines.append("%s：HP %d → %d · 压力 %d → %d" % [member.display_name, member.hp_before, member.hp_after, member.stress_before, member.stress_after])
	if change.has("injury_change"): lines.append("腿伤已治疗，移动惩罚解除；本次未补血或取得物资。")
	if change.has("card_id"): lines.append("共享牌库新增「%s」。" % preload("res://cards/card_catalog.gd").get_card(change.card_id).display_name)
	if change.has("missing_recovery"): lines.append("已找回原来的伙伴并送回犬舍；需休整一场有效冒险，当前队伍保持不变。")
	show_change("\n".join(lines))

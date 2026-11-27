extends AcceptDialog
## 读取意图中已经保存的分数，不为界面重新评分。
var battle: Node
var body: RichTextLabel

func setup(controller: Node) -> void:
	battle = controller
	title = "目标评分 · 当前意图"
	ok_button_text = "关闭"
	min_size = Vector2i(700, 440)
	body = RichTextLabel.new()
	body.custom_minimum_size = Vector2(680, 380)
	body.selection_enabled = true
	body.bbcode_enabled = false
	body.add_theme_font_size_override("normal_font_size", 15)
	add_child(body)

func refresh() -> void:
	var lines := PackedStringArray()
	for enemy in battle.get_enemy_planning_order():
		var plan: RefCounted = battle._display_intent(enemy)
		if plan == null: continue
		lines.append("%s%s" % [enemy.display_name, "（已锁定）" if enemy == battle.current_acting_unit else "（预览）"])
		lines.append("行动：" + battle._describe_intent(enemy, plan))
		lines.append("合法候选：")
		for row: Dictionary in plan.candidate_scores:
			var parts := PackedStringArray()
			for part: Dictionary in row.breakdown:
				parts.append("%s %.2f×%.2f=%+.2f" % [part.label, part.value, part.weight, part.points])
			lines.append("  %s：总分 %.2f\n    %s" % [row.name, row.score, "；".join(parts)])
		lines.append("选中：%s\n原因：%s\n" % [plan.target_unit.display_name if is_instance_valid(plan.target_unit) else "无", plan.target_reason])
	body.text = "\n".join(lines) if not lines.is_empty() else "没有存活敌人。"

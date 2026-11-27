extends "res://run/run_node_ui.gd"


func show_shop(state: RefCounted, model: RefCounted) -> void:
	var members: Array[Dictionary] = []
	for member: RefCounted in state.living_members():
		var format_text: String = "%s\nHP%d · 压力%d" if state.uses_integration_adventure() else "%s · HP%d · 压力%d"
		members.append({"id": member.run_member_id, "title": format_text % [member.display_name, member.current_hp, member.current_stress]})
	var choices: Array[Dictionary] = []
	for product: Dictionary in model.get_products():
		var effect: String = "获得%d份食物" % int(product.food) if product.has("food") else ("为一名受伤队员恢复%d%%最大生命，向上取整" % roundi(float(product.heal_fraction) * 100) if product.has("heal_fraction") else "为一名队员降低%d压力" % int(product.get("calm", 0)))
		if product.get("treat_injury", false): effect = "治疗一名活动队员的一项持续腿伤；不补血或减压。"
		if product.get("offer_card", false):
			effect = "向共享牌库添加「%s」。" % _card_name(product.card_id) if not String(product.card_id).is_empty() else "当前没有可加入的训练牌。"
		choices.append({"id": product.id, "title": product.title, "description": "%d 货币 · 剩余库存 %d\n\n%s\n最终确认后扣费并生效。" % [product.price, product.stock, effect], "disabled": model.quote(product.id).is_empty()})
	if state.survival_rules_version >= 3:
		var opportunity: Dictionary = preload("res://run/recruitment_opportunity_model.gd").current(state)
		if not opportunity.is_empty() and not opportunity.completed:
			choices.append({"id": "HIRE_COMPANION", "title": "雇佣旅伴", "description": "5货币 · 支付路费邀请旅伴同行。\n查看候选与满员换人，最终确认才付款；取消不扣费。", "disabled": false})
	show_choices("商店 · 生存服务", "食物 %d · 货币 %d · 医疗/安神先选择队员 · 关闭重开保留库存。" % [state.supply.food, state.supply.currency], choices, members, model.recipient_id)
	skip_button.text = "离开商店"
	skip_button.show()
	next_button.hide()


func show_purchase_confirmation(transaction: Dictionary) -> void:
	var effect := "食物 %d → %d" % [transaction.food_before, transaction.food_after]
	if not String(transaction.run_member_id).is_empty():
		effect = "%s\nHP %d → %d · 压力 %d → %d" % [transaction.display_name, transaction.hp_before, transaction.hp_after, transaction.stress_before, transaction.stress_after]
	if transaction.has("injury_id"): effect += "\n治疗腿伤，解除移动惩罚。"
	if transaction.has("card_id"): effect = "向共享牌库添加「%s」。" % _card_name(transaction.card_id)
	show_confirmation("确认购买：%s\n\n花费 %d 货币 · 货币 %d → %d\n库存 %d → %d\n\n%s\n\n确认前不扣费，不发放服务。" % [transaction.product_title, transaction.price, transaction.currency_before, transaction.currency_after, transaction.stock_before, transaction.stock_after, effect], transaction.product_id)
	_hint.text = "购买尚未提交；取消返回相同库存。"
	confirm_button.text = "确认购买"
	cancel_button.text = "取消购买"
	skip_button.hide()


func show_purchase_result(transaction: Dictionary) -> void:
	var text := "已购买：%s\n货币 %d → %d · 食物 %d → %d\n库存剩余 %d" % [transaction.product_title, transaction.currency_before, transaction.currency_after, transaction.food_before, transaction.food_after, transaction.stock_after]
	if not String(transaction.run_member_id).is_empty(): text += "\n%s · HP %d → %d · 压力 %d → %d" % [transaction.display_name, transaction.hp_before, transaction.hp_after, transaction.stress_before, transaction.stress_after]
	if transaction.has("injury_change"): text += "\n腿伤已治疗，移动惩罚解除。"
	if transaction.has("card_id"): text += "\n共享牌库新增「%s」。" % _card_name(transaction.card_id)
	show_change(text)
	next_button.text = "继续浏览"
	next_button.show()
	skip_button.text = "离开商店"
	skip_button.show()
	skip_button.disabled = false


func _card_name(id: String) -> String:
	return preload("res://cards/card_catalog.gd").get_card(id).display_name

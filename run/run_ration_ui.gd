extends "res://run/run_node_ui.gd"

const Config = preload("res://run/run_survival_config.gd")


func show_rations(state: RefCounted, model: RefCounted) -> void:
	var rows: Array[Dictionary] = []
	var lines := PackedStringArray()
	for member: RefCounted in state.living_members():
		var fed: bool = model.selected_ids.has(member.run_member_id)
		rows.append({"id": member.run_member_id, "title": member.display_name + (" · 已配粮" if fed else " · 将挨饿")})
		lines.append("%s · %s\n饥饿 %d → %d · 压力 %d → %d" % [member.display_name, "获得 %d 份口粮" % state.food_per_member() if fed else "本次没有口粮", member.hunger, maxi(0, member.hunger - Config.FED_HUNGER_RECOVERY) if fed else member.hunger + Config.HUNGER_GAIN, member.current_stress, member.current_stress if fed else mini(Config.MAX_STRESS, member.current_stress + Config.HUNGER_STRESS)])
	show_choices("食物不足 · 分配口粮", "食物 %d · 本次需要 %d · 可配粮 %d 人 · 已配粮 %d 人" % [state.supply.food, state.route_food_cost(), model.max_fed(), model.selected_ids.size()], [], rows)
	for id: String in member_buttons: member_buttons[id].button_pressed = model.selected_ids.has(id)
	change_label.text = "\n\n".join(lines) + "\n\n确认前不扣粮、不进入房间；取消返回地图。"
	change_label.show()
	skip_button.hide()
	next_button.hide()
	confirm_button.show()
	confirm_button.text = "确认配粮并前进"
	confirm_button.disabled = not model.can_confirm()
	cancel_button.show()
	cancel_button.text = "取消前进"
	cancel_button.disabled = false

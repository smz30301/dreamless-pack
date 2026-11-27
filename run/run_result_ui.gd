extends Control

signal restart_same_seed_requested()
signal new_run_requested()

const State = preload("res://run/run_state.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Profile = preload("res://run/run_route_profile.gd")
const Survival = preload("res://run/run_survival_config.gd")
const ROLE_NAMES := {"COMPLEMENT": "互补", "BRIDGE": "桥接", "WILDCARD": "探索", "RANDOM": "随机候选"}
const RECRUIT_SOURCES := {"RESCUE": "救援同行", "EVENT": "事件邀请", "SHOP": "旅商雇佣"}
const NODE_NAMES := {RouteNode.NodeType.BATTLE: "战斗", RouteNode.NodeType.REST: "休息", RouteNode.NodeType.CARD_REWARD: "卡牌奖励", RouteNode.NodeType.TRAIT_REWARD: "特质奖励", RouteNode.NodeType.RECRUIT: "招募", RouteNode.NodeType.EVENT: "Event", RouteNode.NodeType.SHOP: "Shop", RouteNode.NodeType.ELITE_BATTLE: "精英战斗", RouteNode.NodeType.BOSS_BATTLE: "Boss原型"}

var restart_button: Button
var new_run_button: Button
var scroll: ScrollContainer
var summary_label: RichTextLabel
var title_label: Label
var snapshot: Dictionary = {}


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var background := ColorRect.new()
	background.color = Color(0.045, 0.065, 0.095, 1)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	title_label = _label(column, "短 Run · 结果")
	title_label.add_theme_font_size_override("font_size", 26)
	_label(column, "本次 Run 结果与队伍状态")
	scroll = ScrollContainer.new()
	scroll.name = "RunSummaryScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.105, 0.15, 1)
	style.border_color = Color(0.3, 0.38, 0.47, 1)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 16
	style.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", style)
	scroll.add_child(panel)
	summary_label = RichTextLabel.new()
	summary_label.name = "RunSummary"
	summary_label.fit_content = true
	summary_label.scroll_active = false
	summary_label.selection_enabled = true
	summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_label.add_theme_font_size_override("normal_font_size", 16)
	panel.add_child(summary_label)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	column.add_child(actions)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(spacer)
	restart_button = _button(actions, "相同种子重新组队")
	restart_button.name = "RestartSameSeed"
	restart_button.tooltip_text = "返回组队界面，保留本次种子；下次开始创建全新的 Run。"
	restart_button.pressed.connect(func() -> void:
		if not restart_button.disabled: restart_same_seed_requested.emit())
	new_run_button = _button(actions, "新种子重新组队")
	new_run_button.name = "NewRun"
	new_run_button.tooltip_text = "返回组队界面并选择新种子；下次开始创建全新的 Run。"
	new_run_button.pressed.connect(func() -> void:
		if not new_run_button.disabled: new_run_requested.emit())
	restart_button.disabled = true
	new_run_button.disabled = true


func show_summary(data: Dictionary) -> void:
	snapshot = data.duplicate(true)
	show()
	var phase: int = int(snapshot.get("run_phase", -1))
	var outcome := "主动撤退 RETREATED" if snapshot.get("run_outcome", "") == "RETREATED" else _outcome_name(phase)
	var dungeon: bool = Profile.uses_dungeon(snapshot.get("route_profile", -1))
	var campaign: Dictionary = snapshot.get("campaign", {})
	title_label.text = ("地下城冒险 · " if dungeon else "短 Run · ") + outcome
	var route: Dictionary = snapshot.get("route_definition", {})
	var route_name: String = "七层分支路线" if not snapshot.get("route_graph", {}).is_empty() else String(route.get("display_name", "未配置"))
	if dungeon: route_name = "V3 · 八层地下城分支地图（24 个候选房间）"
	if not campaign.is_empty(): route_name = "Campaign V4 · 标准三章 + 可选隐藏第四章"
	var completed: Array = snapshot.get("completed_battles", [])
	var partial: Dictionary = snapshot.get("abandoned_battle_snapshot", {})
	var diagnostics: Dictionary = snapshot.get("run_diagnostics", {})
	var members: Array = snapshot.get("party_members", [])
	var completed_rounds: int = 0
	var wins: int = 0
	var losses: int = 0
	for result: Dictionary in completed:
		completed_rounds += int(result.get("round_count", 0))
		if result.get("result_type", "") == "VICTORY": wins += 1
		elif result.get("result_type", "") == "DEFEAT": losses += 1
	var partial_rounds: int = int(partial.get("round_count", 0))
	var living: int = 0
	var dead_names := PackedStringArray()
	var acquired: int = 0
	var replaced: int = 0
	var skipped: int = 0
	var member_lines := PackedStringArray()
	for index: int in members.size():
		var member: Dictionary = members[index]
		var progress := _progress_member(String(member.get("run_member_id", "")), partial)
		var hp: int = int(progress.get("current_hp", member.get("current_hp", 0)))
		var alive: bool = bool(progress.get("is_alive", member.get("is_alive", false))) and hp > 0
		if alive and member.get("is_active", true): living += 1
		elif not alive: dead_names.append(String(member.get("display_name", "成员 %d" % (index + 1))))
		acquired += int(member.get("skills_acquired", 0))
		replaced += int(member.get("skills_replaced", 0))
		member_lines.append(_member_text(index, member, progress))
	for reward: Dictionary in snapshot.get("selected_rewards", []):
		if reward.get("type", "") == "SKIP": skipped += 1
	var route_nodes: Array = route.get("battle_nodes", [])
	var graph: Dictionary = snapshot.get("route_graph", {})
	var battle_total: int = (graph.get("layers", []).size() + 1) >> 1 if not graph.is_empty() else route_nodes.size()
	if not campaign.is_empty(): battle_total = 9 + campaign.get("elite_results", {}).size() + (2 if campaign.get("secret_entered", false) else 0)
	var battle_text := "已完成战斗：%d / %d（胜利 %d / 失败 %d）" % [completed.size(), battle_total, wins, losses]
	if snapshot.get("survival_rules_version", 0) >= 3: battle_text = "已完成战斗：%d（胜利 %d / 失败 %d）" % [completed.size(), wins, losses]
	var lines := PackedStringArray([
		"结果：" + outcome,
		"种子：%d" % int(snapshot.get("run_seed", 0)),
		"路线：%s" % route_name,
		battle_text,
		"完整战斗轮数：%d" % completed_rounds,
	])
	if dungeon and campaign.is_empty():
		lines.append("到达：%s · 已完成房间 %d / 8 · %s" % ["START" if int(snapshot.get("current_floor_index", -1)) < 0 else "第 %d 层" % (int(snapshot.current_floor_index) + 1), snapshot.get("completed_node_ids", []).size(), "已抵达 END" if phase == State.RunPhase.RUN_VICTORY else "未抵达 END"])
		lines.append(_survival_text())
	if not campaign.is_empty():
		lines.append("结局：%s · 到达第%d章 · 完成章节 %s\n标准章节完成：%s · 隐藏章完成：%s · 隐藏线索 %d/3\n总访问房间 %d · 总完成房间 %d · 精英记录 %d" % [campaign.get("final_ending", "IN_PROGRESS"), campaign.get("current_chapter", 1), str(campaign.get("completed_chapters", [])), str(campaign.get("campaign_completed", false)), str(campaign.get("secret_chapter_completed", false)), campaign.get("secret_clue_count", 0), snapshot.get("all_visited_node_ids", []).size(), snapshot.get("all_completed_node_ids", []).size(), campaign.get("elite_results", {}).size()])
		lines.append(_survival_text())
	if not partial.is_empty():
		lines.append("未完成战斗：第 %d 场 · %d 轮（不计入已完成战斗）" % [int(snapshot.get("current_room_index", 0)) + 1, partial_rounds])
		lines.append("总轮数：%d（完整战斗 %d + 未完成战斗 %d）" % [completed_rounds + partial_rounds, completed_rounds, partial_rounds])
		lines.append("生命、压力与生死采用放弃前战斗快照；未完成战斗不增加存活场次。")
	else:
		lines.append("总轮数：%d" % completed_rounds)
	var configuration_error: String = String(snapshot.get("configuration_error", ""))
	if not configuration_error.is_empty(): lines.append("配置错误：" + configuration_error)
	lines.append("调试辅助：%s · 清场次数：%d · 清除敌人：%d" % ["是 DEBUG_ASSISTED" if snapshot.get("debug_assisted", false) else "否 NATURAL", int(diagnostics.get("debug_clear_count", 0)), int(diagnostics.get("debug_enemies_cleared", 0))])
	lines.append("样本标签仅表示是否使用一键清场，不代表自然通关或胜率。")
	if not campaign.is_empty():
		lines[lines.size() - 2] = "样本来源：%s · 调试清场 %d 次" % [snapshot.get("sample_kind", "PLAYER_SESSION"), int(snapshot.get("debug_clear_count", 0))]
		lines[lines.size() - 1] = "受控与调试样本不计作自然游玩时长或胜率证明。"
	lines.append("\n队伍：存活 %d / %d · 阵亡 %d" % [living, members.size(), dead_names.size()])
	lines.append("当前/最终存活人数：%d / 4 · 成员历史：%d" % [living, members.size()])
	var recruitment_lines := PackedStringArray(["\n招募历史"])
	for change: Dictionary in snapshot.get("recruitment_history", []):
		var source_name: String = RECRUIT_SOURCES.get(change.get("source_type", ""), "招募节点三选一")
		if change.get("type", "") == "SKIP": recruitment_lines.append("第 %d 战后：放弃%s" % [int(change.after_battle), source_name] if change.has("source_type") else "第 %d 战后：跳过招募" % int(change.after_battle))
		else:
			recruitment_lines.append("第 %d 战后 · %s：%s（%s）· 来源：%s" % [int(change.after_battle), String(change.node_id), String(change.candidate.display_name), String(change.get("run_member_id", "")), source_name])
			if change.has("cost"): recruitment_lines.append("  同行消耗：%d食物 / %d货币" % [change.cost.food, change.cost.currency])
			if change.get("type", "") == "REPLACE": recruitment_lines.append("  替换离队 DISMISSED：%s（%s），不计入死亡" % [String(change.get("dismissed_member", {}).get("display_name", "")), String(change.get("dismissed_member_id", ""))])
	if snapshot.get("recruitment_history", []).is_empty(): recruitment_lines.append("无")
	lines.append("\n".join(recruitment_lines))
	lines.append("死亡历史：%d 名（保留成员记录，不占存活容量）" % snapshot.get("death_history", []).size())
	lines.append("逃跑 FLED：%d 名" % members.filter(func(member: Dictionary) -> bool: return member.get("departure_reason", "") == "FLED").size())
	lines.append("离队 DISMISSED：%d 名" % members.filter(func(member: Dictionary) -> bool: return member.get("departure_reason", "") == "DISMISSED").size())
	lines.append("阵亡成员：" + ("、".join(dead_names) if not dead_names.is_empty() else "无"))
	lines.append("获得技能：%d · 替换技能：%d · 跳过奖励：%d" % [acquired, int(diagnostics.get("skills_replaced", replaced)), int(diagnostics.get("skills_skipped", skipped))])
	lines.append("\n" + _final_deck_text())
	lines.append("\n" + _final_traits_text(members))
	lines.append("\n" + _route_history_text())
	lines.append("\n" + _card_rewards_text())
	lines.append("\n" + _trait_rewards_text(members))
	lines.append("\n" + _rest_choices_text(members))
	if dungeon: lines.append("\n" + _event_shop_text())
	lines.append("\n队伍构筑\n" + "\n\n".join(member_lines))
	lines.append("\n" + _node_diagnostics_text(diagnostics))
	lines.append("随机候选/选中：技能 %d/%d · 卡牌 %d/%d" % [int(diagnostics.get("skills_offered_random", 0)), int(diagnostics.get("skills_selected_random", 0)), int(diagnostics.get("cards_offered_random", 0)), int(diagnostics.get("cards_selected_random", 0))])
	lines.append("\n战斗统计")
	lines.append("对敌直接伤害：%d · 承受伤害：%d\n承受压力：%d · 恐慌次数：%d" % [int(diagnostics.get("total_damage", 0)), int(diagnostics.get("total_damage_taken", 0)), int(diagnostics.get("total_stress_received", 0)), int(diagnostics.get("total_panics", 0))])
	summary_label.text = "\n".join(lines)
	scroll.scroll_vertical = 0
	restart_button.disabled = false
	new_run_button.disabled = false


func _final_deck_text() -> String:
	var deck: Dictionary = snapshot.get("run_deck_state", {})
	if deck.is_empty():
		return "最终共享牌库\n未提供牌库数据。"
	var ids: Array = deck.get("card_definition_ids", [])
	var counts: Dictionary = {}
	for id: String in ids:
		counts[id] = int(counts.get(id, 0)) + 1
	var card_names := PackedStringArray()
	for definition: Cards.CardData in Cards.get_cards():
		if counts.has(definition.id):
			card_names.append("%s × %d" % [definition.display_name, int(counts[definition.id])])
	for id: String in counts:
		if Cards.get_card(id) == null:
			card_names.append("未知卡牌 × %d" % int(counts[id]))
	return "最终共享牌库：%d 张\n%s" % [ids.size(), " · ".join(card_names) if not card_names.is_empty() else "空牌库"]


func _final_traits_text(members: Array) -> String:
	var lines := PackedStringArray(["最终特质"])
	for member: Dictionary in members:
		lines.append("%s：%s" % [_member_name(String(member.get("run_member_id", "")), members), _trait_name(String(member.get("trait_id", "")))])
	if members.is_empty():
		lines.append("无队伍成员。")
	return "\n".join(lines)


func _route_history_text() -> String:
	var lines := PackedStringArray(["已访问路线"])
	var graph: Dictionary = snapshot.get("route_graph", {})
	var nodes: Dictionary = graph.get("nodes", {})
	var visited: Array = graph.get("visited_node_ids", [])
	var completed: Array = graph.get("completed_node_ids", [])
	var campaign: bool = snapshot.has("campaign")
	if campaign:
		nodes = snapshot.get("campaign_rooms", {})
		visited = snapshot.get("all_visited_node_ids", [])
		completed = snapshot.get("all_completed_node_ids", [])
	if graph.is_empty():
		lines.append("未使用分支路线。")
	elif visited.is_empty():
		lines.append("尚未进入节点。")
	for id: String in visited:
		var node: Dictionary = nodes.get(id, {})
		if node.is_empty():
			continue
		var lane: int = int(node.get("lane_index", 0))
		var lane_name: String = ["左侧", "中央", "右侧"][clampi(lane, 0, 2)] if snapshot.get("route_profile", -1) == Profile.ROUTE_PROFILE_DUNGEON_V3 else ("左侧" if lane == 0 else "右侧")
		if campaign: lane_name = "第%d章 · 位置%d" % [int(node.get("preview_data", {}).get("chapter_index", 1)), lane + 1]
		var room_name: String = NODE_NAMES.get(int(node.get("node_type", -1)), "未知节点")
		if int(node.get("node_type", -1)) == RouteNode.NodeType.REST and snapshot.get("route_profile", -1) == Profile.ROUTE_PROFILE_DUNGEON_V3: room_name = "Camp"
		lines.append("第 %d 层 · %s · %s（%s，%s）" % [int(node.get("layer_index", 0)) + 1, room_name, node.get("display_name", "未知内容"), lane_name, "已完成" if completed.has(id) else "未完成"])
	return "\n".join(lines)


func _card_rewards_text() -> String:
	var lines := PackedStringArray(["卡牌奖励"])
	var history: Array = snapshot.get("card_reward_history", [])
	if history.is_empty():
		lines.append("无卡牌奖励记录。")
	for reward: Dictionary in history:
		var prefix := "第 %d 层：" % [int(reward.get("layer_index", 0)) + 1]
		if reward.get("type", "") == "SKIP":
			lines.append(prefix + "跳过卡牌奖励（无补偿）。")
		else:
			var definition: Cards.CardData = Cards.get_card(String(reward.get("card_id", "")))
			var card_name := String(definition.display_name) if definition != null else "未知卡牌"
			lines.append(prefix + "获得「%s」 · 牌库 %d → %d 张 · %s" % [card_name, int(reward.get("deck_size_before", 0)), int(reward.get("deck_size_after", 0)), _role_name(String(reward.get("selected_role", "")))])
	return "\n".join(lines)


func _trait_rewards_text(members: Array) -> String:
	var lines := PackedStringArray(["特质奖励"])
	var history: Array = snapshot.get("trait_reward_history", [])
	if history.is_empty():
		lines.append("无特质奖励记录。")
	for reward: Dictionary in history:
		var prefix := "第 %d 层 · %s：" % [int(reward.get("layer_index", 0)) + 1, _member_name(String(reward.get("run_member_id", "")), members)]
		if reward.get("type", "") == "SKIP":
			lines.append(prefix + "跳过特质奖励（无补偿）。")
		else:
			var before := _trait_name(String(reward.get("trait_before", reward.get("replaced_trait_id", ""))))
			var after := _trait_name(String(reward.get("trait_after", reward.get("trait_id", ""))))
			lines.append(prefix + "%s → %s（%s，%s）" % [before, after, "替换" if reward.get("type", "") == "REPLACE" else "装备", _role_name(String(reward.get("selected_role", "")))])
	return "\n".join(lines)


func _rest_choices_text(members: Array) -> String:
	var lines := PackedStringArray(["休息选择"])
	var history: Array = snapshot.get("rest_history", [])
	var options := {"HEAL_SINGLE": "处理伤势", "STRESS_SINGLE": "安抚情绪", "GROUP": "集体休整", "FORAGE": "寻找补给"}
	if history.is_empty():
		lines.append("无休息记录。")
	for rest: Dictionary in history:
		var prefix := "第 %d 层 · " % [int(rest.get("layer_index", 0)) + 1]
		if rest.get("type", "") == "SKIP":
			lines.append(prefix + "跳过休息（无补偿）。")
			continue
		lines.append(prefix + "%s：实际恢复生命 +%d · 实际降低压力 %d" % [options.get(String(rest.get("option_id", "")), "未知恢复选项"), int(rest.get("hp_restored", 0)), int(rest.get("stress_removed", 0))])
		if rest.get("room_type", "") == "CAMP": lines.append("  食物 %d → %d（+%d）" % [int(rest.get("food_before", 0)), int(rest.get("food_after", 0)), int(rest.get("food_gained", 0))])
		for change: Dictionary in rest.get("member_changes", []):
			lines.append("  %s：生命 %d → %d（+%d），压力 %d → %d（降低 %d）" % [_member_name(String(change.get("run_member_id", "")), members), int(change.get("hp_before", 0)), int(change.get("hp_after", 0)), int(change.get("hp_restored", 0)), int(change.get("stress_before", 0)), int(change.get("stress_after", 0)), int(change.get("stress_removed", 0))])
	return "\n".join(lines)


func _node_diagnostics_text(diagnostics: Dictionary) -> String:
	return "路线与奖励统计\n访问节点：战斗 %d · 休息 %d · 卡牌 %d · 特质 %d\n卡牌：候选 %d · 选中 %d · 跳过 %d\n卡牌角色：互补 %d/%d · 桥接 %d/%d · 探索 %d/%d（候选/选中）\n特质：候选 %d · 选中 %d · 替换 %d · 跳过 %d\n特质角色：互补 %d/%d · 桥接 %d/%d · 探索 %d/%d（候选/选中）\n休息：处理伤势 %d · 安抚情绪 %d · 集体休整 %d · 跳过 %d\n实际恢复生命：%d · 实际降低压力：%d" % [
		int(diagnostics.get("battle_nodes_visited", 0)), int(diagnostics.get("rest_nodes_visited", 0)), int(diagnostics.get("card_nodes_visited", 0)), int(diagnostics.get("trait_nodes_visited", 0)),
		int(diagnostics.get("cards_offered", 0)), int(diagnostics.get("cards_selected", 0)), int(diagnostics.get("cards_skipped", 0)),
		int(diagnostics.get("cards_offered_complement", 0)), int(diagnostics.get("cards_selected_complement", 0)), int(diagnostics.get("cards_offered_bridge", 0)), int(diagnostics.get("cards_selected_bridge", 0)), int(diagnostics.get("cards_offered_wildcard", 0)), int(diagnostics.get("cards_selected_wildcard", 0)),
		int(diagnostics.get("traits_offered", 0)), int(diagnostics.get("traits_selected", 0)), int(diagnostics.get("traits_replaced", 0)), int(diagnostics.get("traits_skipped", 0)),
		int(diagnostics.get("traits_offered_complement", 0)), int(diagnostics.get("traits_selected_complement", 0)), int(diagnostics.get("traits_offered_bridge", 0)), int(diagnostics.get("traits_selected_bridge", 0)), int(diagnostics.get("traits_offered_wildcard", 0)), int(diagnostics.get("traits_selected_wildcard", 0)),
		int(diagnostics.get("rest_heal_single", 0)), int(diagnostics.get("rest_stress_single", 0)), int(diagnostics.get("rest_group", 0)), int(diagnostics.get("rest_skipped", 0)), int(diagnostics.get("hp_restored", 0)), int(diagnostics.get("stress_removed", 0)),
	]


func _member_name(member_id: String, members: Array) -> String:
	for index: int in members.size():
		var member: Dictionary = members[index]
		if String(member.get("run_member_id", "")) == member_id:
			return "成员 %d · %s" % [index + 1, String(member.get("display_name", "未命名"))]
	return "未指定成员"


func _trait_name(id: String) -> String:
	var definition: Resource = Traits.get_trait(id)
	return String(definition.display_name) if definition != null else ("无特质" if id.is_empty() else "未知特质")


func _role_name(role: String) -> String:
	return String(ROLE_NAMES.get(role, "未标注"))


func _member_text(index: int, member: Dictionary, progress: Dictionary) -> String:
	var definition: Resource = NormalCatalog.get_character(String(member.get("template_id", "")))
	var max_hp: int = int(member.get("stats_snapshot", {}).get("max_hp", definition.stats.max_hp if definition != null and definition.stats != null else 0))
	var hp: int = int(progress.get("current_hp", member.get("current_hp", 0)))
	var stress: int = int(progress.get("current_stress", member.get("current_stress", 0)))
	var alive: bool = bool(progress.get("is_alive", member.get("is_alive", false))) and hp > 0
	var lines := PackedStringArray([
		"成员 %d · %s · %s" % [index + 1, String(member.get("display_name", "未命名")), "逃跑 FLED" if member.get("departure_reason", "") == "FLED" else ("离队 DISMISSED" if not member.get("is_active", true) else ("存活" if alive else "阵亡"))],
		"生命：%d / %d · 压力：%d · 饥饿：%d" % [hp, max_hp, stress, int(member.get("hunger", 0))],
	])
	var skills: Array = member.get("active_skill_ids", [])
	for slot: int in skills.size():
		var skill_id: String = String(skills[slot])
		var skill: Resource = Skills.get_skill(skill_id)
		lines.append("技能槽 %d：%s" % [slot + 1, skill.display_name if skill != null else ("空槽" if skill_id.is_empty() else "未知技能")])
	var trait_id: String = String(member.get("trait_id", ""))
	var trait_definition: Resource = Traits.get_trait(trait_id)
	lines.append("特质：" + (String(trait_definition.display_name) if trait_definition != null else ("无特质" if trait_id.is_empty() else "未知特质")))
	lines.append("存活场次：%d · 获得技能：%d · 替换技能：%d · 跳过奖励：%d" % [int(member.get("battles_survived", 0)), int(member.get("skills_acquired", 0)), int(member.get("skills_replaced", 0)), int(member.get("skills_skipped", 0))])
	lines.append("累计承受伤害：%d · 累计承受压力：%d" % [int(member.get("damage_taken_total", 0)), int(member.get("stress_received_total", 0))])
	var source := "初始成员" if member.get("source", "INITIAL") == "INITIAL" else "第 %d 战后招募" % int(member.get("joined_after_battle", 0))
	if RECRUIT_SOURCES.has(member.get("source", "")): source = RECRUIT_SOURCES[member.source] + " · 第%d战后" % int(member.get("joined_after_battle", 0))
	var metrics: Dictionary = snapshot.get("run_diagnostics", {}).get("member_metrics", {}).get(member.get("run_member_id", ""), {})
	lines.append("来源：%s · 参战 %d 场\n造成伤害 %d · 实际治疗 %d" % [source, int(metrics.get("battles_participated", member.get("battles_participated", 0))), int(metrics.get("damage_dealt", 0)), int(metrics.get("healing_done", 0))])
	lines.append("ID：%s · 加入节点：%s" % [String(member.get("run_member_id", "")), String(member.get("source_node_id", "START"))])
	if member.get("departure_reason", "") == "DISMISSED": lines.append("离队：第 %d 层 · DISMISSED" % (int(member.get("dismissed_floor", -1)) + 1))
	var stats: Dictionary = member.get("stats_snapshot", {})
	lines.append("属性：攻击 %d · 敏捷 %d · 法术 %s · 沉着 %s" % [int(stats.get("attack_power", 0)), int(stats.get("agility", 0)), preload("res://meta/persistent_dog_view.gd").hidden_value(member, "spell_power"), preload("res://meta/persistent_dog_view.gd").hidden_value(member, "composure")])
	return "\n".join(lines)


func _survival_text() -> String:
	var supply: Dictionary = snapshot.get("supply_state", {})
	var income: int = 0
	var spent: int = 0
	for row: Dictionary in supply.get("currency_gains", []): income += int(row.currency_after) - int(row.currency_before)
	for row: Dictionary in supply.get("currency_expenses", []): spent += int(row.price)
	var lines := PackedStringArray(["\n生存资源", "食物：初始 %d · 本局获得 %d · 消耗 %d · 最终 %d · 缺粮 %d 次" % [Survival.INITIAL_FOOD, int(supply.get("food_gained_total", 0)) - Survival.INITIAL_FOOD, int(supply.get("food_consumed_total", 0)), int(supply.get("food", 0)), int(supply.get("shortage_count", 0))], "货币：初始 %d · 获得 %d · 消费 %d · 最终 %d" % [Survival.INITIAL_CURRENCY, income, spent, int(supply.get("currency", 0))], "逐层配给记录"])
	for move: Dictionary in supply.get("movement_history", []):
		lines.append("%s → %s：食物 %d → %d / 需要 %d%s" % [move.from_node_id, move.to_node_id, int(move.food_before), int(move.food_after), int(move.required), " · 缺粮" if move.shortage else ""])
		for change: Dictionary in move.member_changes:
			lines.append("  %s：%s · 饥饿 %d → %d · 压力 %d → %d" % [change.run_member_id, "初始免费入场" if int(move.required) == 0 else ("已进食" if change.fed else "未进食"), int(change.hunger_before), int(change.hunger_after), int(change.stress_before), int(change.stress_after)])
	return "\n".join(lines)


func _event_shop_text() -> String:
	var lines := PackedStringArray(["Event 历史"])
	if snapshot.get("event_history", []).is_empty(): lines.append("无")
	for row: Dictionary in snapshot.get("event_history", []):
		lines.append("第 %d 层 · %s：%s · 食物 %d → %d · 货币 %d → %d" % [int(row.layer_index) + 1, row.event_title, row.choice_title, int(row.food_before), int(row.food_after), int(row.currency_before), int(row.currency_after)])
		for change: Dictionary in row.member_changes:
			lines.append("  %s：生命 %d → %d · 压力 %d → %d" % [change.display_name, int(change.hp_before), int(change.hp_after), int(change.stress_before), int(change.stress_after)])
	lines.append("\nShop 历史")
	if snapshot.get("shop_visit_history", []).is_empty(): lines.append("无")
	for visit: Dictionary in snapshot.get("shop_visit_history", []):
		lines.append("第 %d 层 · %s：购买 %d 次 · 剩余库存 %s" % [int(visit.layer_index) + 1, visit.node_id, visit.purchases.size(), str(visit.stock_remaining)])
		for row: Dictionary in visit.purchases:
			lines.append("  %s · %s · 消费 %d · 食物 +%d · 生命 +%d · 压力降低 %d" % [row.product_title, row.display_name, int(row.price), int(row.food_after) - int(row.food_before), int(row.hp_after) - int(row.hp_before), int(row.stress_before) - int(row.stress_after)])
	return "\n".join(lines)


func _progress_member(member_id: String, partial: Dictionary) -> Dictionary:
	for member: Dictionary in partial.get("party_states", []):
		if String(member.get("run_member_id", "")) == member_id: return member
	return {}


func _outcome_name(phase: int) -> String:
	match phase:
		State.RunPhase.RUN_VICTORY: return "胜利 VICTORY"
		State.RunPhase.RUN_DEFEAT: return "失败 DEFEAT"
		State.RunPhase.ABANDONED: return "已放弃 ABANDONED"
	return "未结束"


func _label(parent: Control, text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Control, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(220, 44)
	parent.add_child(button)
	return button

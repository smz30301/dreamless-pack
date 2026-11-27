extends RefCounted

const RunState = preload("res://run/run_state.gd")
const RunMember = preload("res://run/run_party_member_state.gd")
const ResultData = preload("res://run/battle_result_data.gd")
const NormalCatalog = preload("res://characters/normal_character_catalog.gd")
const BossResult = preload("res://combat/boss_result_adapter.gd")
const MechanicDefinition = preload("res://combat/boss_encounter_definition.gd")
const AdventureEconomy = preload("res://content_integration/adventure_economy.gd")


static func validate_result(state: RunState, result: Dictionary) -> String:
	if state == null or state.run_phase != RunState.RunPhase.BATTLE_RESULT:
		return "只有战斗结算阶段可以回写成员状态。"
	if not ResultData.is_plain(result):
		return "战斗结果必须是纯数据，不能包含节点或资源引用。"
	for key: String in ["result_type", "encounter_id", "round_count", "party_states", "surviving_party_states", "dead_run_member_ids", "combat_diagnostics_snapshot", "configuration_error"]:
		if not result.has(key):
			return "战斗结果缺少字段：" + key
	if not result.configuration_error is String or not result.configuration_error.is_empty():
		return "配置错误不能作为正常战斗结果回写。"
	if not result.result_type is String or result.result_type not in ["VICTORY", "DEFEAT"]:
		return "战斗结果类型必须是胜利或失败。"
	if state.route_graph == null and state.route_definition == null:
		return "Run 缺少当前路线定义。"
	var expected_encounter := state.current_encounter_id()
	if expected_encounter.is_empty() or not result.encounter_id is String or result.encounter_id != expected_encounter:
		return "战斗结果与当前路线遭遇不一致。"
	if state.completed_battles.size() != state.current_room_index:
		return "当前房间的战斗结果已回写，或完成记录顺序无效。"
	if state.campaign != null:
		var node := state.route_graph.get_node(state.current_node_id)
		var expected := MechanicDefinition.for_room(state.campaign.current_chapter, node.node_type, int(node.preview_data.boss_seed), node.node_id)
		var mechanic_error := BossResult.validate(result, expected)
		if not mechanic_error.is_empty(): return mechanic_error
	if not result.round_count is int or result.round_count < 1:
		return "正常战斗结果的轮次必须大于零。"
	if not result.get("debug_assisted", false) is bool or not result.get("debug_clear_used", false) is bool or not result.get("debug_enemies_cleared", 0) is int or int(result.get("debug_enemies_cleared", 0)) < 0:
		return "调试清场结算字段无效。"
	if bool(result.get("debug_clear_used", false)) != (int(result.get("debug_enemies_cleared", 0)) > 0) or bool(result.get("debug_assisted", false)) != bool(result.get("debug_clear_used", false)):
		return "调试辅助标记与清场数量不一致。"
	if not result.party_states is Array or not result.surviving_party_states is Array or not result.dead_run_member_ids is Array or not result.combat_diagnostics_snapshot is Dictionary:
		return "战斗结果中的成员名单或诊断数据类型无效。"
	var expected_members: Dictionary = {}
	for member: RunMember in state.battle_members():
		if member.run_member_id.is_empty() or expected_members.has(member.run_member_id):
			return "Run 入场成员 ID 为空或重复。"
		expected_members[member.run_member_id] = member
	if expected_members.is_empty() or result.party_states.size() != expected_members.size():
		return "战斗结果必须包含本场全部入场成员。"
	var party_rows: Dictionary = {}
	var alive_count: int = 0
	for value: Variant in result.party_states:
		if not value is Dictionary:
			return "战斗成员结算状态必须是字典。"
		var row: Dictionary = value
		for key: String in ["run_member_id", "template_id", "current_hp", "current_stress", "is_alive", "active_skill_ids", "trait_id"]:
			if not row.has(key):
				return "战斗成员结算缺少字段：" + key
		if not row.run_member_id is String or not expected_members.has(row.run_member_id) or party_rows.has(row.run_member_id):
			return "战斗结果包含未知或重复成员 ID。"
		var error := _validate_party_state(row, expected_members[row.run_member_id])
		if not error.is_empty():
			return "%s：%s" % [row.run_member_id, error]
		party_rows[row.run_member_id] = row
		if row.is_alive and not row.get("fled", false):
			alive_count += 1
	if result.result_type == "VICTORY" and alive_count == 0:
		return "胜利结果必须至少有一个存活成员。"
	if result.result_type == "DEFEAT" and alive_count != 0:
		return "失败结果必须没有仍在场的存活成员。"
	var seen_survivors: Dictionary = {}
	for value: Variant in result.surviving_party_states:
		if not value is Dictionary:
			return "存活成员结算状态必须是字典。"
		var row: Dictionary = value
		if not row.get("run_member_id") is String:
			return "存活成员缺少有效成员 ID。"
		var member_id: String = row.run_member_id
		if not party_rows.has(member_id) or seen_survivors.has(member_id) or not party_rows[member_id].is_alive or party_rows[member_id].get("fled", false) or row != party_rows[member_id]:
			return "存活名单与全队结算不一致，或存在重复成员。"
		seen_survivors[member_id] = true
	if seen_survivors.size() != alive_count:
		return "存活名单未包含所有存活成员。"
	var seen_dead: Dictionary = {}
	for value: Variant in result.dead_run_member_ids:
		if not value is String:
			return "阵亡成员 ID 必须是字符串。"
		var member_id: String = value
		if not party_rows.has(member_id) or seen_dead.has(member_id) or party_rows[member_id].is_alive:
			return "阵亡名单与全队结算不一致，或存在重复成员。"
		seen_dead[member_id] = true
	var dead_count: int = party_rows.values().filter(func(row: Dictionary) -> bool: return not row.is_alive).size()
	if seen_dead.size() != dead_count:
		return "阵亡名单未包含所有阵亡成员。"
	var fled_ids: Variant = result.get("fled_run_member_ids", [])
	if not fled_ids is Array: return "逃跑名单类型无效。"
	var expected_fled: Array = []
	for row: Dictionary in party_rows.values():
		if row.get("fled", false): expected_fled.append(row.run_member_id)
	if fled_ids != expected_fled: return "逃跑名单与实际离场状态不一致。"
	for row: Dictionary in party_rows.values():
		if state.survival_rules_version >= 2:
			if not row.get("fled") is bool or row.get("mental_state") != preload("res://combat/mental_state_model.gd").state(row.current_stress): return "精神状态与压力不一致。"
			if row.fled != (expected_members[row.run_member_id].departure_reason == "FLED"): return "战斗逃跑缺少 Run 提交记录。"
	if RunState.RouteProfile.uses_dungeon(state.route_profile) and result.result_type == "VICTORY":
		var budget := _victory_budget(state)
		if not state.supply.can_grant("VICTORY:" + state.current_node_id, budget.food, budget.currency):
			return "战斗补给重复或资源状态无效。"
	if state.campaign != null and result.result_type == "VICTORY":
		var node := state.route_graph.get_node(state.current_node_id)
		if node.node_type == RunState.RouteNode.NodeType.ELITE_BATTLE and not state.supply.can_grant("ELITE:" + node.node_id, RunState.ChapterConfig.ELITE_FOOD, RunState.ChapterConfig.ELITE_CURRENCY): return "精英额外补给重复。"
	return ""


static func _validate_party_state(row: Dictionary, member: RunMember) -> String:
	if not row.template_id is String or row.template_id != member.template_id:
		return "角色模板与 Run 成员不一致。"
	var definition := NormalCatalog.get_character(member.template_id)
	if definition == null or definition.stats == null:
		return "正式角色模板或属性无效。"
	if not row.current_hp is int or row.current_hp < 0 or row.current_hp > int(member.stats_snapshot.max_hp):
		return "当前生命超出正式属性范围。"
	if not row.current_stress is int or row.current_stress < 0 or row.current_stress > 6:
		return "当前压力必须在零至六之间。"
	if not row.is_alive is bool or row.is_alive != (row.current_hp > 0):
		return "存活标记与当前生命不一致。"
	if not row.active_skill_ids is Array or row.active_skill_ids != member.active_skill_ids:
		return "战斗结果不能改变成员主动技能构筑。"
	if not row.trait_id is String or row.trait_id != member.trait_id:
		return "战斗结果不能改变成员特质。"
	return ""


static func apply_result(state: RunState, result: Dictionary) -> String:
	var error := validate_result(state, result)
	if not error.is_empty():
		return error
	var stored_result: Dictionary = result.duplicate(true)
	if RunState.RouteProfile.uses_dungeon(state.route_profile): stored_result["node_id"] = state.current_node_id
	if state.campaign != null:
		stored_result["chapter_index"] = state.campaign.current_chapter
		stored_result["room_type"] = state.route_graph.get_node(state.current_node_id).node_type
		if state.uses_integration_adventure(): stored_result["battlefield_id"] = state.route_graph.get_node(state.current_node_id).preview_data.battlefield_id
	if stored_result.get("debug_clear_used", false):
		state.debug_assisted = true
		state.debug_clear_count += 1
		state.debug_enemies_cleared_total += int(stored_result.get("debug_enemies_cleared", 0))
	var members_by_id: Dictionary = {}
	for member: RunMember in state.battle_members():
		members_by_id[member.run_member_id] = member
	for row: Dictionary in result.party_states:
		var member: RunMember = members_by_id[row.run_member_id]
		member.current_hp = row.current_hp
		member.current_stress = row.current_stress
		member.is_alive = row.is_alive
		member.battles_participated += 1
		if not member.is_alive:
			state.death_history.append({"run_member_id": member.run_member_id, "template_id": member.template_id,
				"room_index": state.current_room_index, "node_id": state.current_node_id, "encounter_id": result.encounter_id})
		if result.result_type == "VICTORY" and member.is_alive and member.is_active:
			member.battles_survived += 1
	if state.survival_rules_version >= 1:
		for member: RunMember in members_by_id.values():
			preload("res://run/run_injury_state.gd").settle(member, state.current_node_id, state.campaign.current_chapter if state.campaign != null else 1)
	state.completed_battles.append(stored_result)
	if RunState.RouteProfile.uses_dungeon(state.route_profile) and result.result_type == "VICTORY":
		var budget := _victory_budget(state)
		state.supply.grant("VICTORY:" + state.current_node_id, "BATTLE_VICTORY", budget.food, budget.currency)
	if state.campaign != null and not result.get("mechanic_result", {}).is_empty():
		var facts: Dictionary = result.mechanic_result.duplicate(true)
		facts["result_type"] = result.result_type
		facts["debug_assisted"] = result.get("debug_assisted", false)
		if facts.kind == "BOSS": state.campaign.current().boss_result = facts
		else:
			state.campaign.elite_results[state.current_node_id] = facts
			if result.result_type == "VICTORY": state.supply.grant("ELITE:" + state.current_node_id, "ELITE_VICTORY", RunState.ChapterConfig.ELITE_FOOD, RunState.ChapterConfig.ELITE_CURRENCY)
	return ""


static func _victory_budget(state: RunState) -> Dictionary:
	if state.uses_integration_adventure(): return AdventureEconomy.WIN_BUDGET[state.campaign.current_chapter]
	return {"food": RunState.Survival.VICTORY_FOOD, "currency": RunState.Survival.VICTORY_CURRENCY}

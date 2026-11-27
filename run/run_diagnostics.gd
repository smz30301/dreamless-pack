extends RefCounted

const State = preload("res://run/run_state.gd")
const Effect = preload("res://combat/combat_effect_data.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")

var data: Dictionary = {}


func _init() -> void:
	data = _empty_metrics()


func rebuild(state: State, offer_history: Array, started_entries: Array, partial: Dictionary = {}) -> Dictionary:
	var rebuilt := _empty_metrics()
	if state == null:
		data = rebuilt
		return export_data()
	for member in state.party_members:
		if member != null and not member.run_member_id.is_empty():
			rebuilt.member_metrics[member.run_member_id] = {"damage_dealt": 0, "damage_taken": 0, "stress_received": 0, "panics": 0, "healing_done": 0, "battles_participated": 0}
	var started_rooms: Dictionary = {}
	for value: Variant in started_entries:
		if not value is Dictionary: continue
		var entry: Dictionary = value
		var room: int = int(entry.get("room_index", -1))
		if room < 0 or started_rooms.has(room): continue
		started_rooms[room] = true
		rebuilt.battles_started += 1
		for id: String in entry.get("run_member_ids", []):
			if rebuilt.member_metrics.has(id): rebuilt.member_metrics[id].battles_participated += 1
		if entry.get("run_member_ids", []) is Array and entry.get("run_member_ids", []).size() == 1:
			rebuilt.single_survivor_battles += 1
	var completed_rooms: Dictionary = {}
	var dead_members: Dictionary = {}
	for room: int in state.completed_battles.size():
		var result: Dictionary = state.completed_battles[room]
		if result.get("result_type", "") not in ["VICTORY", "DEFEAT"]: continue
		completed_rooms[room] = true
		if result.result_type == "VICTORY":
			rebuilt.battles_won += 1
			rebuilt.rooms_completed += 1
		else:
			rebuilt.battles_lost += 1
		rebuilt.total_rounds += maxi(0, int(result.get("round_count", 0)))
		_add_battle(rebuilt, result, dead_members)
	var partial_room: int = int(partial.get("room_index", -1))
	if not partial.is_empty() and partial_room >= 0 and not completed_rooms.has(partial_room) and String(partial.get("configuration_error", "")).is_empty() and partial.get("result_type", "") != "CONFIGURATION_ERROR":
		rebuilt.partial_battle_included = true
		rebuilt.total_rounds += maxi(0, int(partial.get("round_count", 0)))
		_add_battle(rebuilt, partial, dead_members)
	rebuilt.party_deaths = dead_members.size()
	_add_offers(rebuilt, offer_history)
	_add_rewards(rebuilt, state.selected_rewards)
	_add_route_nodes(rebuilt, state)
	_add_node_offers(rebuilt, state.card_offer_history, "cards")
	_add_node_offers(rebuilt, state.trait_offer_history, "traits")
	_add_node_rewards(rebuilt, state.card_reward_history, "cards")
	_add_node_rewards(rebuilt, state.trait_reward_history, "traits")
	_add_rest(rebuilt, state.rest_history)
	rebuilt.dungeon_rooms_completed = state.completed_node_ids.size()
	if state.campaign != null: rebuilt.dungeon_rooms_completed = state.campaign.visited_ids(true).size()
	rebuilt.recruits_added = state.recruitment_history.filter(func(row: Dictionary) -> bool: return row.type == "RECRUIT").size()
	rebuilt.recruits_replaced = state.recruitment_history.filter(func(row: Dictionary) -> bool: return row.type == "REPLACE").size()
	rebuilt.dismissed_members = state.party_members.filter(func(member: RefCounted) -> bool: return member.departure_reason == "DISMISSED").size()
	rebuilt.camp_forage = state.rest_history.filter(func(row: Dictionary) -> bool: return row.get("option_id", "") == "FORAGE").size()
	rebuilt.events_resolved = state.event_history.size()
	rebuilt.shop_visits = state.shop_visit_history.size()
	rebuilt.shop_purchases = state.shop_purchase_history.size()
	rebuilt.food_consumed = state.supply.food_consumed_total
	rebuilt.food_shortages = state.supply.shortage_count
	data = rebuilt
	return export_data()


func export_data() -> Dictionary:
	return data.duplicate(true)


func _empty_metrics() -> Dictionary:
	return {
		"battles_started": 0, "battles_won": 0, "battles_lost": 0, "rooms_completed": 0,
		"skills_offered_complement": 0, "skills_offered_bridge": 0, "skills_offered_wildcard": 0, "skills_offered_diversity": 0,
		"skills_selected_complement": 0, "skills_selected_bridge": 0, "skills_selected_wildcard": 0, "skills_selected_diversity": 0,
		"skills_offered_random": 0, "skills_selected_random": 0,
		"skills_replaced": 0, "skills_skipped": 0, "party_deaths": 0, "single_survivor_battles": 0,
		"total_damage": 0, "total_damage_taken": 0, "total_stress_received": 0, "total_panics": 0,
		"total_rounds": 0, "partial_battle_included": false, "member_metrics": {},
		"debug_clear_used": false, "debug_clear_count": 0, "debug_enemies_cleared": 0,
		"battle_nodes_visited": 0, "rest_nodes_visited": 0, "card_nodes_visited": 0, "trait_nodes_visited": 0,
		"cards_offered": 0, "cards_offered_complement": 0, "cards_offered_bridge": 0, "cards_offered_wildcard": 0,
		"cards_selected": 0, "cards_skipped": 0,
		"cards_selected_complement": 0, "cards_selected_bridge": 0, "cards_selected_wildcard": 0,
		"cards_offered_random": 0, "cards_selected_random": 0,
		"traits_offered": 0, "traits_offered_complement": 0, "traits_offered_bridge": 0, "traits_offered_wildcard": 0,
		"traits_selected": 0, "traits_replaced": 0, "traits_skipped": 0,
		"traits_selected_complement": 0, "traits_selected_bridge": 0, "traits_selected_wildcard": 0,
		"rest_heal_single": 0, "rest_stress_single": 0, "rest_group": 0, "rest_skipped": 0,
		"hp_restored": 0, "stress_removed": 0,
		"recruit_nodes_visited": 0, "event_nodes_visited": 0, "shop_nodes_visited": 0,
		"dungeon_rooms_completed": 0, "recruits_added": 0, "recruits_replaced": 0, "dismissed_members": 0,
		"camp_forage": 0, "events_resolved": 0, "shop_visits": 0, "shop_purchases": 0,
		"food_consumed": 0, "food_shortages": 0,
		"metric_definitions": {
			"total_damage": "玩家对敌方的实际直接伤害；不含木箱、自伤或环境伤害。",
			"total_damage_taken": "玩家实际承受的全部生命伤害，包含环境伤害。",
			"total_stress_received": "玩家压力效果实际应用值，包含触发恐慌前达到阈值的压力。",
			"single_survivor_battles": "入场时只有一位存活成员的战斗。",
			"rooms_completed": "胜利通过的房间；失败结算不算通关。",
			"nodes_visited": "按路线实际访问记录统计各类节点，包含当前尚未完成或放弃的节点。",
			"cards_offered": "卡牌节点各次唯一候选生成的卡牌总数；缓存重放不重复统计。",
			"traits_offered": "特性节点各成员各次唯一候选生成的特性总数；缓存重放不重复统计。",
			"reward_roles": "候选及选择的角色分类按实际 selected_role 统计，不把请求角色或回退计作成功联动。",
			"cards_selected": "实际加入共享牌库的卡牌数量；跳过单独统计。",
			"traits_selected": "实际新增或替换的特性数量；替换同时计入 traits_replaced。",
			"rest_actions": "每个休息节点最多统计一次已完成的单体治疗、安抚、集体休整或跳过。",
			"hp_restored": "休息历史记录的实际生命恢复值，已受最大生命限制；不计作战斗治疗或负伤害。",
			"stress_removed": "休息历史记录的实际压力减少值；不抵减战斗承受压力。",
		},
	}


func _add_battle(metrics: Dictionary, result: Dictionary, dead_members: Dictionary) -> void:
	if result.get("debug_clear_used", false):
		metrics.debug_clear_used = true
		metrics.debug_clear_count += 1
		metrics.debug_enemies_cleared += int(result.get("debug_enemies_cleared", 0))
	var members: Dictionary = metrics.member_metrics
	for id: Variant in result.get("dead_run_member_ids", []):
		if id is String and members.has(id): dead_members[id] = true
	for value: Variant in result.get("party_states", []):
		if not value is Dictionary: continue
		var row: Dictionary = value
		var id: String = String(row.get("run_member_id", ""))
		if members.has(id) and row.get("is_alive", true) == false and int(row.get("current_hp", 1)) == 0:
			dead_members[id] = true
	var snapshot: Dictionary = result.get("combat_diagnostics_snapshot", {})
	var units: Dictionary = snapshot.get("units", {})
	for id: String in members:
		var unit: Dictionary = units.get(id, {})
		if unit.get("team", "") != "player": continue
		var amount: int = maxi(0, int(unit.get("damage_taken", 0)))
		members[id].damage_taken += amount
		metrics.total_damage_taken += amount
	for value: Variant in snapshot.get("events", []):
		if not value is Dictionary: continue
		var event: Dictionary = value
		if event.get("kind", "") != "EFFECT": continue
		var target: String = String(event.get("target", ""))
		if int(event.get("effect", -1)) == Effect.Type.ADD_STRESS and members.has(target):
			var applied: int = maxi(0, int(event.get("stress_applied", 0)))
			members[target].stress_received += applied
			metrics.total_stress_received += applied
			if event.get("panic_triggered", false) == true:
				members[target].panics += 1
				metrics.total_panics += 1
		elif int(event.get("effect", -1)) == Effect.Type.DAMAGE:
			var source: Dictionary = event.get("unit", {})
			var source_id: String = String(source.get("id", ""))
			var target_unit: Dictionary = units.get(target, {})
			if source.get("team", "") != "player" or not members.has(source_id) or target_unit.get("team", "") != "enemy": continue
			var actual: int = maxi(0, int(event.get("actual", 0)))
			members[source_id].damage_dealt += actual
			metrics.total_damage += actual
		elif int(event.get("effect", -1)) == Effect.Type.HEAL:
			var source: Dictionary = event.get("unit", {})
			var source_id: String = String(source.get("id", ""))
			if source.get("team", "") == "player" and members.has(source_id): members[source_id].healing_done += maxi(0, int(event.get("actual", 0)))


func _add_offers(metrics: Dictionary, history: Array) -> void:
	var seen: Dictionary = {}
	for value: Variant in history:
		if not value is Dictionary: continue
		var entry: Dictionary = value
		var key := "%d|%s|%d" % [int(entry.get("room_index", -1)), String(entry.get("run_member_id", "")), int(entry.get("generation_count", -1))]
		if seen.has(key): continue
		seen[key] = true
		var plan: Dictionary = entry.get("plan", {})
		for slot: Dictionary in plan.get("slots", []):
			var field := "skills_offered_" + String(slot.get("selected_role", "")).to_lower()
			if metrics.has(field): metrics[field] += 1


func _add_rewards(metrics: Dictionary, rewards: Array) -> void:
	var seen: Dictionary = {}
	for value: Variant in rewards:
		if not value is Dictionary: continue
		var reward: Dictionary = value
		var room: int = int(reward.get("room_index", -1))
		if room < 0 or seen.has(room): continue
		seen[room] = true
		if reward.get("type", "") == "SKIP":
			metrics.skills_skipped += 1
		elif reward.get("type", "") in ["ADD", "REPLACE"]:
			var field := "skills_selected_" + String(reward.get("selected_role", "")).to_lower()
			if metrics.has(field): metrics[field] += 1
			if reward.type == "REPLACE": metrics.skills_replaced += 1


func _add_route_nodes(metrics: Dictionary, state: State) -> void:
	if state.route_graph == null: return
	var fields: Dictionary = {
		RouteNode.NodeType.BATTLE: "battle_nodes_visited", RouteNode.NodeType.REST: "rest_nodes_visited",
		RouteNode.NodeType.CARD_REWARD: "card_nodes_visited", RouteNode.NodeType.TRAIT_REWARD: "trait_nodes_visited",
		RouteNode.NodeType.RECRUIT: "recruit_nodes_visited", RouteNode.NodeType.EVENT: "event_nodes_visited", RouteNode.NodeType.SHOP: "shop_nodes_visited",
	}
	var seen: Dictionary = {}
	var ids: Array[String] = state.route_graph.visited_node_ids if state.campaign == null else state.campaign.visited_ids()
	var campaign_rooms: Dictionary = state.campaign.all_rooms() if state.campaign != null else {}
	fields[RouteNode.NodeType.ELITE_BATTLE] = "battle_nodes_visited"
	fields[RouteNode.NodeType.BOSS_BATTLE] = "battle_nodes_visited"
	for id: String in ids:
		if seen.has(id): continue
		var node: Variant = state.route_graph.get_node(id) if state.campaign == null else campaign_rooms.get(id)
		if node == null or not fields.has(node.node_type): continue
		seen[id] = true
		metrics[fields[node.node_type]] += 1


func _add_node_offers(metrics: Dictionary, history: Array, prefix: String) -> void:
	var seen: Dictionary = {}
	for value: Variant in history:
		if not value is Dictionary: continue
		var entry: Dictionary = value
		var node_id := String(entry.get("node_id", ""))
		var generation: int = int(entry.get("generation_count", -1))
		if node_id.is_empty() or generation < 0: continue
		var key := "%s|%s|%d" % [node_id, String(entry.get("run_member_id", "")), generation]
		if seen.has(key): continue
		seen[key] = true
		var plan: Dictionary = entry.get("plan", {})
		for slot_value: Variant in plan.get("slots", []):
			if not slot_value is Dictionary: continue
			var slot: Dictionary = slot_value
			metrics[prefix + "_offered"] += 1
			var field := prefix + "_offered_" + String(slot.get("selected_role", "")).to_lower()
			if metrics.has(field): metrics[field] += 1


func _add_node_rewards(metrics: Dictionary, history: Array, prefix: String) -> void:
	var seen: Dictionary = {}
	for value: Variant in history:
		if not value is Dictionary: continue
		var reward: Dictionary = value
		var node_id := String(reward.get("node_id", ""))
		var type := String(reward.get("type", ""))
		if node_id.is_empty() or seen.has(node_id) or type not in ["ADD", "REPLACE", "SKIP"]: continue
		if prefix == "cards" and type == "REPLACE": continue
		seen[node_id] = true
		if type == "SKIP":
			metrics[prefix + "_skipped"] += 1
		else:
			metrics[prefix + "_selected"] += 1
			var field := prefix + "_selected_" + String(reward.get("selected_role", "")).to_lower()
			if metrics.has(field): metrics[field] += 1
			if type == "REPLACE": metrics.traits_replaced += 1


func _add_rest(metrics: Dictionary, history: Array) -> void:
	var fields: Dictionary = {"HEAL_SINGLE": "rest_heal_single", "STRESS_SINGLE": "rest_stress_single", "GROUP": "rest_group"}
	var seen: Dictionary = {}
	for value: Variant in history:
		if not value is Dictionary: continue
		var change: Dictionary = value
		var node_id := String(change.get("node_id", ""))
		var type := String(change.get("type", ""))
		if node_id.is_empty() or seen.has(node_id): continue
		if type == "SKIP":
			seen[node_id] = true
			metrics.rest_skipped += 1
		elif type == "REST" and fields.has(String(change.get("option_id", ""))):
			seen[node_id] = true
			metrics[fields[change.option_id]] += 1
			metrics.hp_restored += maxi(0, int(change.get("hp_restored", 0)))
			metrics.stress_removed += maxi(0, int(change.get("stress_removed", 0)))

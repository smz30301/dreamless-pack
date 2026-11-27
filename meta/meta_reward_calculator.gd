extends RefCounted

const Config = preload("res://meta/meta_reward_config.gd")
const Meta = preload("res://meta/meta_state.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Plain = preload("res://run/battle_result_data.gd")


static func calculate(snapshot: Dictionary) -> Dictionary:
	var outcome: String = str(snapshot.get("run_outcome", ""))
	if not Config.OUTCOME_PERCENT.has(outcome) or not str(snapshot.get("configuration_error", "")).is_empty(): return {}
	if not Plain.is_plain(snapshot): return {}
	for key: String in ["completed_battles", "party_members", "recruitment_history", "node_history", "shop_purchase_history"]:
		if not snapshot.get(key, []) is Array: return {}
		for row: Variant in snapshot.get(key, []):
			if not row is Dictionary: return {}
	for key: String in ["run_diagnostics", "supply_state", "route_graph"]:
		if not snapshot.get(key, {}) is Dictionary: return {}
	var stats: Dictionary = Meta.defaults().statistics
	stats.total_runs = 1
	stats.debug_assisted_runs = 1 if snapshot.get("debug_assisted", false) else 0
	match outcome:
		"VICTORY": stats.victories = 1
		"RETREATED": stats.retreats = 1
		"DEFEAT": stats.defeats = 1
		"ABANDONED": stats.abandoned = 1
	for battle: Dictionary in snapshot.get("completed_battles", []):
		if battle.get("result_type") not in ["VICTORY", "DEFEAT"]: continue
		stats.battles_completed += 1
		if battle.result_type == "VICTORY": stats.battles_won += 1
		var dead: Dictionary = {}
		for event: Dictionary in battle.get("combat_diagnostics_snapshot", {}).get("events", []):
			var unit: Dictionary = event.get("unit", {})
			if event.get("kind") == "DEATH" and unit.get("team") == "enemy" and not str(unit.get("id", "")).is_empty(): dead[str(unit.id)] = true
		stats.enemies_defeated += dead.size()
		stats.max_party_size = maxi(stats.max_party_size, battle.get("party_states", []).size())
	stats.battles_started = maxi(stats.battles_completed, int(snapshot.get("run_diagnostics", {}).get("battles_started", 0)))
	var graph: Dictionary = snapshot.get("route_graph", {})
	var visited: Array = snapshot.get("visited_node_ids", [])
	var nodes: Dictionary = graph.get("nodes", {})
	var campaign: bool = snapshot.has("campaign")
	if campaign:
		if not snapshot.get("campaign") is Dictionary or not snapshot.get("campaign_rooms") is Dictionary or not snapshot.get("all_visited_node_ids") is Array: return {}
		visited = snapshot.all_visited_node_ids
		nodes = snapshot.campaign_rooms
	var unique: Dictionary = {}
	for id: String in visited:
		if unique.has(id): continue
		unique[id] = true
		var node: Dictionary = nodes.get(id, {})
		stats.highest_floor = maxi(stats.highest_floor, int(node.get("layer_index", -1)) + 1)
		if campaign: stats.highest_floor = maxi(stats.highest_floor, (int(node.get("preview_data", {}).get("chapter_index", 1)) - 1) * 6 + int(node.get("layer_index", -1)) + 1)
		if node.get("node_type") == Room.NodeType.EVENT: stats.events_seen += 1
		if node.get("node_type") == Room.NodeType.SHOP: stats.shops_used += 1
	stats.rooms_visited = unique.size()
	for recruit: Dictionary in snapshot.get("recruitment_history", []):
		if recruit.get("type") not in ["RECRUIT", "REPLACE"]: continue
		stats.dogs_recruited += 1
		stats.max_party_size = maxi(stats.max_party_size, int(recruit.get("living_count_after", 0)))
	for member: Dictionary in snapshot.get("party_members", []):
		if member.get("departure_reason") == "DISMISSED": stats.dogs_dismissed += 1
	stats.max_party_size = maxi(stats.max_party_size, snapshot.get("starting_party", []).size())
	stats.shop_purchases = snapshot.get("shop_purchase_history", []).size()
	var supply: Dictionary = snapshot.get("supply_state", {})
	stats.food_consumed = int(supply.get("food_consumed_total", 0))
	for row: Dictionary in supply.get("food_history", []): stats.food_gained += maxi(0, int(row.get("food_after", 0)) - int(row.get("food_before", 0)))
	for row: Dictionary in supply.get("currency_gains", []): stats.currency_gained += maxi(0, int(row.get("currency_after", 0)) - int(row.get("currency_before", 0)))
	var breakdown: Dictionary = {"battles": stats.battles_completed * Config.BATTLE, "enemies": stats.enemies_defeated * Config.ENEMY, "events": stats.events_seen * Config.EVENT, "recruitment": stats.dogs_recruited * Config.RECRUIT, "victory": Config.VICTORY if outcome == "VICTORY" else 0}
	var base: int = 0
	for amount: int in breakdown.values(): base += amount
	var percentage: int = Config.OUTCOME_PERCENT[outcome]
	var total: int = floori(float(base) * percentage / Config.PERCENT)
	if outcome == "DEFEAT": total = maxi(Config.DEFEAT_MINIMUM, total)
	var record := {"rules_version": Config.RULES_VERSION, "run_id": str(snapshot.get("run_id", "")), "run_seed": int(snapshot.get("run_seed", 0)),
		"run_outcome": outcome, "research_points": total, "base_points": base, "reward_percent": percentage,
		"debug_assisted": bool(snapshot.get("debug_assisted", false)), "breakdown": breakdown, "statistics": stats}
	if campaign:
		record["campaign"] = snapshot.campaign.duplicate(true)
		record["sample_kind"] = snapshot.get("sample_kind", "PLAYER_SESSION")
	return record

extends RefCounted

const State = preload("res://run/run_state.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Catalog = preload("res://run/run_event_catalog.gd")
const Seeds = preload("res://run/run_seed.gd")
const Injuries = preload("res://run/run_injury_state.gd")
const Config = preload("res://run/run_survival_config.gd")
const AdventureEvents = preload("res://content_integration/adventure_events.gd")
const AdventureEconomy = preload("res://content_integration/adventure_economy.gd")

var state: State
var node_id: String = ""
var recipient_id: String = ""
var offers_cache: Dictionary = {}
var resolved: bool = false
var last_change: Dictionary = {}
var generation_count: int = 0


func _init(run_state: State) -> void:
	state = run_state
	for row: Dictionary in state.event_offer_history:
		offers_cache[row.node_id] = row.plan.duplicate(true)
		generation_count += 1


func _current_node() -> RefCounted:
	if state == null or state.run_phase != State.RunPhase.REST_NODE or state.route_graph == null or not State.RouteProfile.uses_dungeon(state.route_profile): return null
	var node := state.route_graph.get_node(state.current_node_id)
	return node if node != null and node.node_type == Room.NodeType.EVENT else null


func begin_node() -> bool:
	var node := _current_node()
	if node == null or state.living_members().is_empty(): return false
	if node_id != node.node_id:
		node_id = node.node_id
		recipient_id = ""
		resolved = false
		last_change = {}
	if not offers_cache.has(node_id):
		var rng := RandomNumberGenerator.new()
		rng.seed = Seeds.event_seed(state.run_seed, node_id)
		if state.campaign != null: rng.seed = int(node.preview_data.event_seed)
		var integrated := state.uses_integration_adventure()
		var plan: Dictionary = AdventureEvents.for_id(node.preview_data.adventure_event_id) if integrated else Catalog.EVENTS[rng.randi_range(0, Catalog.EVENTS.size() - 1)].duplicate(true)
		if plan.is_empty(): return false
		plan["seed"] = rng.seed
		plan["node_id"] = node_id
		if state.campaign != null:
			var clue := {"id": "CAMPAIGN_CLUE", "title": "调查遗迹", "description": "获得一条隐藏路线线索；全队增加2点压力。累计3条并完成第三章可选择隐藏第四章。", "stress_result": 2, "failure_stress": 2}
			if integrated:
				clue["stress"] = 2
				clue["stress_chance"] = 1.0
			plan.choices.append(clue)
		for choice: Dictionary in plan.choices:
			var success := rng.randf() < float(choice.get("chance", 1.0))
			choice["food_result"] = int(choice.get("food", 0)) if success else 0
			choice["currency_result"] = int(choice.get("currency", 0)) if success else 0
			choice["stress_result"] = (int(choice.get("stress", 0)) if rng.randf() < float(choice.get("stress_chance", 0.0)) else 0) + (int(choice.get("failure_stress", 0)) if not success else 0) - int(choice.get("calm", 0))
			if integrated and choice.get("offer_card", false):
				choice["card_id"] = AdventureEconomy.card_for(state.run_deck_state, rng.randi())
				if not choice.card_id.is_empty():
					var card: Resource = AdventureEconomy.Cards.get_card(choice.card_id)
					choice.description += "\n本次卡牌：" + card.display_name
		if state.survival_rules_version >= 1 and plan.id in ["WET_MEDICAL_BOX", "UNDERGROUND_WATER"]:
			plan.choices.append({"id": "INJURY_CARE", "title": "治疗腿伤", "description": "选择一名活动成员治疗持续腿伤；放弃本事件的补血或物资选项。", "treat_injury": true, "food_result": 0, "currency_result": 0, "stress_result": 0})
		if state.survival_rules_version >= 3:
			plan.choices.append({"id": "INVITE_COMPANION", "title": "提供口粮，邀请同行", "description": "查看旅伴候选；最终确认加入时消耗2食物。可取消或放弃，费用尚未提交。", "food_result": 0, "currency_result": 0, "stress_result": 0})
		preload("res://run/missing_dog_recovery.gd").decorate(state, plan)
		offers_cache[node_id] = plan
		state.event_offer_history.append({"node_id": node_id, "plan": plan.duplicate(true)})
		generation_count += 1
	for row: Dictionary in state.event_history:
		if row.node_id == node_id:
			resolved = true
			last_change = row.duplicate(true)
	return true


func get_offer() -> Dictionary:
	return offers_cache.get(node_id, {}).duplicate(true)


func get_recipient() -> RefCounted:
	for member: RefCounted in state.living_members():
		if member.run_member_id == recipient_id: return member
	return null


func select_member(id: String) -> bool:
	if not _eligible() or not state.active_party_member_ids.has(id): return false
	recipient_id = id
	return true


func _eligible() -> bool:
	var node := _current_node()
	return node != null and node.node_id == node_id and not resolved and not state.living_members().is_empty() and not state.event_history.any(func(row: Dictionary) -> bool: return row.node_id == node_id)


func choose(id: String) -> bool:
	if not _eligible(): return false
	for choice: Dictionary in get_offer().get("choices", []):
		if choice.id == id and choice_available(choice): return _commit(choice, "EVENT")
	return false


func skip() -> bool:
	return _commit({"id": "SKIP"}, "SKIP") if _eligible() else false


func choice_available(choice: Dictionary) -> bool:
	if not _eligible(): return false
	var member := get_recipient()
	if float(choice.get("heal_fraction", 0.0)) > 0.0 and (member == null or member.current_hp >= int(member.stats_snapshot.max_hp)): return false
	if choice.get("treat_injury", false) and (state.survival_rules_version < 1 or member == null or Injuries.active(member).is_empty()): return false
	if choice.get("requires_trait", false) and (member == null or member.trait_id.is_empty()): return false
	if choice.get("offer_card", false) and not state.run_deck_state.can_add_card(str(choice.get("card_id", ""))): return false
	var food_cost := int(choice.get("food_cost", 0))
	var currency_cost := int(choice.get("currency_cost", 0))
	return state.supply.can_spend("EVENT_COST:" + node_id, food_cost, currency_cost)


func _commit(choice: Dictionary, kind: String) -> bool:
	var recovery: Dictionary = {}
	if choice.id == "FIND_MISSING":
		recovery = preload("res://run/missing_dog_recovery.gd").receipt(state, get_offer())
		if recovery.is_empty(): return false
	var heal_fraction: float = float(choice.get("heal_fraction", 0.0))
	var recipient := get_recipient()
	var care: bool = choice.get("treat_injury", false)
	if care and (state.survival_rules_version < 1 or recipient == null or Injuries.active(recipient).is_empty()): return false
	if heal_fraction > 0 and (recipient == null or recipient.current_hp >= int(recipient.stats_snapshot.max_hp)): return false
	var food_amount: int = int(choice.get("food_result", 0))
	var currency_amount: int = int(choice.get("currency_result", 0))
	var stress_amount: int = int(choice.get("stress_result", 0))
	var food_cost := int(choice.get("food_cost", 0))
	var currency_cost := int(choice.get("currency_cost", 0))
	if not state.supply.can_grant("EVENT:" + node_id, food_amount, currency_amount): return false
	var changes: Array[Dictionary] = []
	for member: RefCounted in state.living_members():
		var max_hp: int = member.stats_snapshot.max_hp
		if member.current_hp > max_hp or member.current_stress < 0 or member.current_stress > Config.MAX_STRESS: return false
		var heal := ceili(max_hp * heal_fraction) if recipient == member else 0
		changes.append({"run_member_id": member.run_member_id, "display_name": member.display_name,
			"hp_before": member.current_hp, "hp_after": mini(max_hp, member.current_hp + heal),
			"stress_before": member.current_stress, "stress_after": clampi(member.current_stress + stress_amount, 0, Config.MAX_STRESS)})
	var food_before := state.supply.food
	var currency_before := state.supply.currency
	if food_cost > 0 or currency_cost > 0:
		if not state.supply.spend("EVENT_COST:" + node_id, "EVENT_COST", food_cost, currency_cost): return false
	if not state.supply.grant("EVENT:" + node_id, "EVENT_" + String(get_offer().id), food_amount, currency_amount): return false
	for change: Dictionary in changes:
		for member: RefCounted in state.living_members():
			if member.run_member_id == change.run_member_id:
				member.current_hp = change.hp_after
				member.current_stress = change.stress_after
	last_change = {"type": kind, "node_id": node_id, "layer_index": _current_node().layer_index,
		"event_id": get_offer().id, "event_title": get_offer().title, "event_seed": get_offer().seed,
		"choice_id": choice.id, "choice_title": choice.get("title", "安全离开"), "run_member_id": recipient_id if heal_fraction > 0 or care or choice.get("requires_trait", false) else "",
		"food_before": food_before, "food_after": state.supply.food, "currency_before": currency_before,
		"currency_after": state.supply.currency, "member_changes": changes}
	if care: last_change["injury_change"] = Injuries.treat(recipient, "EVENT:" + node_id)
	if choice.get("offer_card", false) and state.run_deck_state.add_card(choice.card_id): last_change["card_id"] = choice.card_id
	if not recovery.is_empty(): last_change["missing_recovery"] = recovery
	state.event_history.append(last_change.duplicate(true))
	if state.campaign != null and choice.id == "CAMPAIGN_CLUE": state.record_campaign_clue()
	resolved = true
	return true

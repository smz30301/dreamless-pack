extends RefCounted

const State = preload("res://run/run_state.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Planner = preload("res://cards/card_offer_planner.gd")
const RandomPlanner = preload("res://run/random_three_offer_planner.gd")
const OfferMode = preload("res://run/reward_offer_mode.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const Seeds = preload("res://run/run_seed.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const ResultData = preload("res://run/battle_result_data.gd")
const ContentAccess = preload("res://meta/meta_content_catalog.gd")

var state: State
var candidate_pool: Array = []
var offers_cache: Dictionary = {}
var offer_history: Array[Dictionary] = []
var reward_generation_count: int = 0
var node_id: String = ""
var resolved: bool = false
var last_change: Dictionary = {}


func _init(run_state: State, pool: Variant = null) -> void:
	state = run_state
	if pool == null:
		candidate_pool.assign(Cards.get_cards())
	elif pool is Array:
		candidate_pool = pool.duplicate()
	if state == null:
		return
	if state.card_pool_snapshot() != null: candidate_pool = ContentAccess.filter_pool("cards", candidate_pool, state.card_pool_snapshot())
	for entry: Dictionary in state.card_offer_history:
		if not entry.get("node_id") is String or not entry.get("plan") is Dictionary or not ResultData.is_plain(entry):
			continue
		if int(entry.get("reward_offer_mode", OfferMode.Mode.SMART_SYNERGY)) != state.reward_offer_mode:
			continue
		if offers_cache.has(entry.node_id):
			continue
		offers_cache[entry.node_id] = entry.plan.duplicate(true)
		offer_history.append(entry.duplicate(true))
		reward_generation_count = maxi(reward_generation_count, int(entry.get("generation_count", -1)) + 1)


func begin_node() -> bool:
	var node := _current_card_node()
	if node == null or state.run_deck_state == null or not state.run_deck_state.validate().is_empty():
		return false
	if node_id == node.node_id:
		return true
	node_id = node.node_id
	resolved = false
	last_change.clear()
	if not offers_cache.has(node_id):
		var generation_count := reward_generation_count
		var reward_seed := Seeds.card_reward_seed(state.run_seed, node_id, generation_count)
		if state.campaign != null: reward_seed = Seeds.campaign_domain_seed("CARD_REWARD", state.run_seed, state.campaign.current_chapter, "%s|%d" % [node_id, generation_count])
		var plan: Dictionary
		if state.reward_offer_mode == OfferMode.Mode.RANDOM_THREE:
			plan = RandomPlanner.plan_cards(candidate_pool, state.run_deck_state.card_definition_ids, reward_seed, state.run_deck_state.max_copy_per_card)
		else:
			plan = Planner.plan(candidate_pool, Synergy.build_context(state), reward_seed, state.run_deck_state.card_definition_ids, state.run_deck_state.max_copy_per_card)
		offers_cache[node_id] = plan.duplicate(true)
		var entry := {"node_id": node_id, "generation_count": generation_count, "reward_offer_mode": state.reward_offer_mode, "plan": plan.duplicate(true)}
		offer_history.append(entry.duplicate(true))
		state.card_offer_history.append(entry.duplicate(true))
		reward_generation_count += 1
	for change: Dictionary in state.card_reward_history:
		if change.get("node_id", "") == node_id:
			resolved = true
			last_change = change.duplicate(true)
			break
	return true


func get_offer() -> Dictionary:
	return offers_cache[node_id].duplicate(true) if offers_cache.has(node_id) else {}


func choose_card(id: String) -> bool:
	if not _eligible() or not get_offer().get("ids", []).has(id) or not state.run_deck_state.can_add_card(id):
		return false
	var selected_slot: Dictionary = {}
	for slot: Dictionary in get_offer().get("slots", []):
		if slot.get("card_id", "") == id:
			selected_slot = slot
			break
	if selected_slot.is_empty():
		return false
	var before: Array[String] = state.run_deck_state.card_definition_ids.duplicate()
	if not state.run_deck_state.add_card(id):
		return false
	_record_change("ADD", id, before, selected_slot)
	return true


func skip() -> bool:
	if not _eligible():
		return false
	_record_change("SKIP", "", state.run_deck_state.card_definition_ids.duplicate(), {})
	return true


func _current_card_node() -> RouteNode:
	if state == null or state.run_phase != State.RunPhase.CARD_REWARD or state.route_graph == null:
		return null
	var node := state.route_graph.get_node(state.current_node_id)
	return node if node != null and node.node_type == RouteNode.NodeType.CARD_REWARD else null


func _eligible() -> bool:
	var node := _current_card_node()
	if node == null or node.node_id != node_id or resolved or state.run_deck_state == null or not state.run_deck_state.validate().is_empty():
		return false
	for change: Dictionary in state.card_reward_history:
		if change.get("node_id", "") == node_id:
			return false
	return true


func _record_change(kind: String, id: String, before: Array[String], selected_slot: Dictionary) -> void:
	var node := _current_card_node()
	last_change = {
		"type": kind, "node_id": node_id, "layer_index": node.layer_index,
		"reward_offer_mode": state.reward_offer_mode,
		"room_index": state.current_room_index, "card_id": id,
		"display_name": Cards.get_card(id).display_name if not id.is_empty() else "跳过卡牌奖励",
		"deck_before": before.duplicate(), "deck_after": state.run_deck_state.card_definition_ids.duplicate(),
		"deck_size_before": before.size(), "deck_size_after": state.run_deck_state.card_definition_ids.size(),
		"requested_role": selected_slot.get("requested_role", ""), "selected_role": selected_slot.get("selected_role", ""),
		"reward_seed": int(get_offer().get("seed", 0)),
	}
	state.card_reward_history.append(last_change.duplicate(true))
	resolved = true

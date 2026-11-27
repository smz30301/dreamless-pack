extends RefCounted
## Explicit allowlists: changing a persisted field requires a schema review.

const RUN: Dictionary = {
	"damage_profile": TYPE_DICTIONARY,
	"individual_run_token": TYPE_STRING, "survival_rules_version": TYPE_INT, "run_seed": TYPE_INT, "run_id": TYPE_STRING, "route_profile": TYPE_INT, "_reward_offer_mode": TYPE_INT,
	"current_room_index": TYPE_INT, "run_phase": TYPE_INT, "run_outcome": TYPE_STRING,
	"_content_snapshot": TYPE_DICTIONARY, "skill_pool_source": TYPE_STRING, "_skill_pool_snapshot": TYPE_ARRAY,
	"completed_battles": TYPE_ARRAY, "selected_rewards": TYPE_ARRAY, "run_diagnostics": TYPE_DICTIONARY,
	"debug_assisted": TYPE_BOOL, "debug_clear_count": TYPE_INT, "debug_enemies_cleared_total": TYPE_INT,
	"node_history": TYPE_ARRAY, "card_reward_history": TYPE_ARRAY, "card_offer_history": TYPE_ARRAY,
	"trait_reward_history": TYPE_ARRAY, "trait_offer_history": TYPE_ARRAY, "rest_history": TYPE_ARRAY,
	"recruit_opportunities": TYPE_DICTIONARY, "active_recruitment_source": TYPE_STRING, "flee_history": TYPE_ARRAY, "recruitment_history": TYPE_ARRAY, "recruit_offer_history": TYPE_ARRAY, "death_history": TYPE_ARRAY,
	"event_offer_history": TYPE_ARRAY, "event_history": TYPE_ARRAY, "shop_inventories": TYPE_DICTIONARY,
	"shop_purchase_history": TYPE_ARRAY, "shop_visit_history": TYPE_ARRAY,
	"_ration_pending_target": TYPE_STRING, "_next_member_number": TYPE_INT,
}
const MEMBER: Dictionary = {
	"run_member_id": TYPE_STRING, "template_id": TYPE_STRING, "display_name": TYPE_STRING,
	"persistent_dog_snapshot": TYPE_DICTIONARY, "character_kind": TYPE_INT, "persistent_dog_id": TYPE_STRING, "is_alive": TYPE_BOOL,
	"is_active": TYPE_BOOL, "departure_reason": TYPE_STRING, "dismissed_floor": TYPE_INT,
	"hunger": TYPE_INT, "current_hp": TYPE_INT, "current_stress": TYPE_INT,
	"active_skill_ids": TYPE_ARRAY, "trait_id": TYPE_STRING, "battles_survived": TYPE_INT,
	"skills_acquired": TYPE_INT, "skills_replaced": TYPE_INT, "skills_skipped": TYPE_INT,
	"damage_taken_total": TYPE_INT, "stress_received_total": TYPE_INT, "source": TYPE_STRING,
	"source_node_id": TYPE_STRING, "joined_after_battle": TYPE_INT, "battles_participated": TYPE_INT,
	"stats_snapshot": TYPE_DICTIONARY, "injuries": TYPE_ARRAY, "injury_battle_ids": TYPE_ARRAY, "injury_history": TYPE_ARRAY,
}
const SUPPLY: Dictionary = {
	"food": TYPE_INT, "currency": TYPE_INT, "food_gained_total": TYPE_INT, "food_consumed_total": TYPE_INT,
	"shortage_count": TYPE_INT, "food_history": TYPE_ARRAY, "currency_gains": TYPE_ARRAY,
	"currency_expenses": TYPE_ARRAY, "movement_history": TYPE_ARRAY, "receipts": TYPE_DICTIONARY,
}
const DECK: Dictionary = {
	"initial_card_ids": TYPE_ARRAY, "card_definition_ids": TYPE_ARRAY, "cards_acquired": TYPE_ARRAY,
	"max_copy_per_card": TYPE_INT, "_configured_initial": TYPE_ARRAY, "_allowed_cards": TYPE_ARRAY, "_uses_build": TYPE_BOOL,
}
const CAMPAIGN: Dictionary = {
	"run_seed": TYPE_INT, "current_chapter": TYPE_INT, "completed_chapters": TYPE_ARRAY,
	"elite_results": TYPE_DICTIONARY, "clues": TYPE_DICTIONARY, "secret_entered": TYPE_BOOL,
	"campaign_completed": TYPE_BOOL, "secret_chapter_completed": TYPE_BOOL, "final_ending": TYPE_STRING,
}
const CHAPTER: Dictionary = {
	"chapter_index": TYPE_INT, "chapter_seed": TYPE_INT, "status": TYPE_STRING,
	"boss_result": TYPE_DICTIONARY, "clear_record": TYPE_DICTIONARY, "entry_snapshot": TYPE_DICTIONARY,
}
const GRAPH: Dictionary = {
	"run_seed": TYPE_INT, "route_profile": TYPE_INT, "layers": TYPE_ARRAY, "current_node_id": TYPE_STRING,
	"visited_node_ids": TYPE_ARRAY, "completed_node_ids": TYPE_ARRAY, "validation_error": TYPE_STRING,
	"diagnostics": TYPE_DICTIONARY, "start_node": TYPE_DICTIONARY, "end_node": TYPE_DICTIONARY,
}
const NODE: Dictionary = {
	"node_id": TYPE_STRING, "node_type": TYPE_INT, "layer_index": TYPE_INT, "lane_index": TYPE_INT,
	"next_node_ids": TYPE_ARRAY, "payload_id": TYPE_STRING, "display_name": TYPE_STRING,
	"preview_data": TYPE_DICTIONARY, "visited": TYPE_BOOL, "selected": TYPE_BOOL,
	"dungeon_node": TYPE_BOOL, "room_seed": TYPE_INT, "incoming_node_ids": TYPE_ARRAY,
}
const MODELS: Dictionary = {
	"reward_model": ["offers_cache", "offer_history", "reward_generation_count", "recipient_id", "pending_skill_id", "resolved", "last_change", "_active_room"],
	"card_reward_model": ["offers_cache", "offer_history", "reward_generation_count", "node_id", "resolved", "last_change"],
	"trait_reward_model": ["offers_cache", "offer_history", "reward_generation_count", "node_id", "recipient_id", "pending_trait_id", "resolved", "last_change", "_pending_old_trait_id"],
	"recruitment_model": ["offers_cache", "node_id", "pending_candidate_id", "pending_dismissed_member_id", "resolved", "last_change", "generation_count"],
	"rest_model": ["node_id", "recipient_id", "resolved", "last_change"],
	"event_model": ["node_id", "recipient_id", "offers_cache", "resolved", "last_change", "generation_count"],
	"shop_model": ["node_id", "recipient_id", "pending", "resolved", "last_change"],
	"ration_model": ["node_id", "selected_ids", "_members", "_origin", "_food"],
}
const CONTROLLER: Dictionary = {
	"meta_run_token": TYPE_STRING, "starting_party": TYPE_ARRAY, "started_entries": TYPE_ARRAY,
	"last_battle_result": TYPE_DICTIONARY, "abandoned_battle_snapshot": TYPE_DICTIONARY,
	"sample_kind": TYPE_STRING,
}


static func capture(object: Object, fields: Variant) -> Dictionary:
	var result: Dictionary = {}
	for key: String in fields:
		var value: Variant = object.get(key)
		result[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	return result


static func apply(object: Object, fields: Dictionary) -> void:
	for key: String in fields:
		var current: Variant = object.get(key)
		if current is Array: current.assign(fields[key].duplicate(true))
		elif current is Dictionary: object.set(key, fields[key].duplicate(true))
		else: object.set(key, fields[key])


static func shape(value: Variant, fields: Dictionary, path: String) -> String:
	if not value is Dictionary: return path + " 必须是字典。"
	for key: Variant in value:
		if not fields.has(key): return path + " 含未知字段：" + str(key)
	for key: String in fields:
		if not value.has(key) or typeof(value[key]) != fields[key]: return path + "." + key + " 缺失或类型错误。"
	return ""

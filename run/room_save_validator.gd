extends RefCounted

const Candidate = preload("res://run/recruit_candidate_data.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const Cards = preload("res://cards/card_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const RouteNode = preload("res://run/run_route_node_data.gd")
const Fields = preload("res://run/run_save_fields.gd")
const OBSERVATION_FIELDS: Dictionary = {"type": TYPE_STRING, "node_id": TYPE_STRING, "layer_index": TYPE_INT, "room_index": TYPE_INT,
	"option_id": TYPE_STRING, "run_member_id": TYPE_STRING, "display_name": TYPE_STRING, "member_changes": TYPE_ARRAY,
	"hp_restored": TYPE_INT, "stress_removed": TYPE_INT, "room_type": TYPE_STRING, "food_before": TYPE_INT, "food_after": TYPE_INT,
	"food_gained": TYPE_INT, "attribute_observation": TYPE_DICTIONARY}
const RECOVERY_FIELDS: Dictionary = {"type": TYPE_STRING, "node_id": TYPE_STRING, "layer_index": TYPE_INT, "event_id": TYPE_STRING,
	"event_title": TYPE_STRING, "event_seed": TYPE_INT, "choice_id": TYPE_STRING, "choice_title": TYPE_STRING, "run_member_id": TYPE_STRING,
	"food_before": TYPE_INT, "food_after": TYPE_INT, "currency_before": TYPE_INT, "currency_after": TYPE_INT,
	"member_changes": TYPE_ARRAY, "missing_recovery": TYPE_DICTIONARY}


static func validate(data: Dictionary, state: RefCounted) -> String:
	var rooms: Dictionary = state.campaign.all_rooms()
	var members: Dictionary = {}
	for member: RefCounted in state.party_members: members[member.run_member_id] = member
	for name: String in data:
		var model: Dictionary = data[name]
		if model.has("recipient_id") and not model.recipient_id.is_empty() and not members.has(model.recipient_id): return name + " 收件成员不存在。"
		if model.has("node_id") and not model.node_id.is_empty() and not rooms.has(model.node_id): return name + " 房间身份不存在。"
		for key: Variant in model.get("offers_cache", {}):
			if not key is String or not model.offers_cache[key] is Dictionary: return name + " 候选缓存类型无效。"
			var error := _plan(model.offers_cache[key], name)
			if not error.is_empty(): return error
	var current: RefCounted = state.route_graph.get_node(state.current_node_id)
	var phase: int = state.run_phase
	if phase in [3, 11, 12, 13, 14] and current == null: return "当前阶段缺少活动房间。"
	if phase == 10 and current != null: return "路线选择阶段不应有未完成房间。"
	if phase == 5:
		var model: Dictionary = data.reward_model
		if model._active_room != state.current_room_index: return "技能奖励房间不一致，禁止重新生成候选。"
		if not model.recipient_id.is_empty():
			var key := "%d|%s" % [state.current_room_index, model.recipient_id]
			if not model.offers_cache.has(key): return "缺少已选成员的技能候选。"
			if not model.pending_skill_id.is_empty() and not model.offers_cache[key].ids.has(model.pending_skill_id): return "待替换技能不在缓存中。"
		elif not model.pending_skill_id.is_empty(): return "待替换技能缺少收件成员。"
	if phase in [12, 13, 14]:
		var names := {12: "card_reward_model", 13: "trait_reward_model", 14: "recruitment_model"}
		var model: Dictionary = data[names[phase]]
		if model.node_id != state.current_node_id: return "奖励模型不属于当前房间。"
		var source_key: String = state.active_recruitment_source if phase == 14 and not state.active_recruitment_source.is_empty() else model.node_id
		if phase in [12, 14] and not model.offers_cache.has(source_key): return "当前房间候选缓存缺失。"
		if phase == 13 and not model.recipient_id.is_empty() and not model.resolved:
			var key: String = model.node_id + "|" + model.recipient_id
			if not model.offers_cache.has(key): return "当前成员特质候选缺失。"
			if not model.pending_trait_id.is_empty() and not model.offers_cache[key].ids.has(model.pending_trait_id): return "待替换特质不在缓存中。"
		if phase == 14 and not model.pending_candidate_id.is_empty():
			if not model.offers_cache[source_key].candidates.any(func(row: Dictionary) -> bool: return row.candidate_id == model.pending_candidate_id): return "待招募成员不在缓存中。"
			if not model.pending_dismissed_member_id.is_empty() and not state.active_party_member_ids.has(model.pending_dismissed_member_id): return "待离队成员已不在活动队伍。"
	if phase == 11:
		var name: String = "event_model" if current.node_type == RouteNode.NodeType.EVENT else ("shop_model" if current.node_type == RouteNode.NodeType.SHOP else "rest_model")
		if data[name].node_id != state.current_node_id: return "功能模型不属于当前房间。"
		if name == "event_model" and not data[name].offers_cache.has(state.current_node_id): return "当前事件候选缺失。"
		if name == "shop_model" and not data[name].pending.is_empty():
			var pending: Dictionary = data[name].pending
			if not pending.get("product_id") is String: return "购买报价缺少商品。"
			var shop := preload("res://run/run_shop_model.gd").new(state)
			shop.node_id = data[name].node_id
			shop.recipient_id = data[name].recipient_id
			if shop.quote(pending.product_id) != pending: return "待购买报价与保存的资源、库存或成员状态不一致。"
	var ration: Dictionary = data.ration_model
	if state._ration_pending_target != ration.node_id: return "配粮事务目标不一致。"
	if not ration.node_id.is_empty():
		var model := preload("res://run/run_ration_model.gd").new(state)
		preload("res://run/run_save_fields.gd").apply(model, ration)
		if phase != 10 or not model.valid_pending() or ration.selected_ids.size() > model.max_fed(): return "配粮事务已失效。"
		var seen: Dictionary = {}
		for id: String in ration.selected_ids:
			if not state.active_party_member_ids.has(id) or seen.has(id): return "配粮对象无效或重复。"
			seen[id] = true
	if state.uses_integration_adventure():
		var error := _adventure_events(data.event_model.offers_cache, state, rooms)
		if not error.is_empty(): return error
	if state.uses_individuals(): return _individual_events(data, state, rooms, members)
	return ""


static func _adventure_events(cache: Dictionary, state: RefCounted, rooms: Dictionary) -> String:
	var offers: Dictionary = {}
	for row: Dictionary in state.event_offer_history:
		var room: Dictionary = rooms.get(row.node_id, {})
		if room.get("node_type") != RouteNode.NodeType.EVENT or not room.visited or offers.has(row.node_id):
			return "整合事件必须来自唯一的已访问房间。"
		var plan: Dictionary = row.plan
		if plan.id != room.preview_data.get("adventure_event_id") or plan.seed != room.preview_data.get("event_seed") or plan.node_id != row.node_id:
			return "整合事件候选与路线已确定的身份不一致。"
		offers[row.node_id] = plan
	if offers != cache: return "整合事件候选缓存与历史不一致。"
	var resolved := {}
	for row: Dictionary in state.event_history:
		var id: String = str(row.get("node_id", ""))
		if resolved.has(id) or not offers.has(id): return "整合事件结算不属于唯一候选。"
		var plan: Dictionary = offers[id]
		if row.get("event_id") != plan.id or row.get("event_seed") != plan.seed:
			return "整合事件结算不能替换已经确定的事件。"
		if row.get("type") == "SKIP":
			if row.get("choice_id") != "SKIP": return "跳过整合事件的凭证无效。"
		elif row.get("type") != "EVENT" or not plan.choices.any(func(choice: Dictionary) -> bool: return choice.id == row.get("choice_id")):
			return "整合事件结算缺少已提供的选项。"
		resolved[id] = true
	return ""


static func _plan(plan: Dictionary, name: String) -> String:
	if not plan.get("seed") is int: return name + " 候选缺少确定性种子。"
	if name == "recruitment_model":
		if not plan.get("candidates") is Array or not plan.get("error") is String: return "招募缓存结构无效。"
		var seen: Dictionary = {}
		for candidate: Variant in plan.candidates:
			if not candidate is Dictionary: return "招募候选不是字典。"
			var error := Candidate.validate_data(candidate)
			if not error.is_empty(): return error
			if not candidate.get("build_description") is String or not candidate.get("build_diagnostics") is Dictionary or seen.has(candidate.candidate_id): return "招募候选描述或唯一身份无效。"
			seen[candidate.candidate_id] = true
	elif name == "event_model":
		for key: String in ["id", "title", "description", "node_id"]:
			if not plan.get(key) is String: return "事件缓存字段无效：" + key
		if not plan.get("choices") is Array: return "事件选项无效。"
		for choice: Variant in plan.choices:
			if not choice is Dictionary: return "事件选项不是字典。"
			for key: String in ["id", "title", "description"]:
				if not choice.get(key) is String: return "事件选项文本无效。"
			for key: String in ["food_result", "currency_result", "stress_result"]:
				if not choice.get(key) is int: return "事件预先判定结果无效。"
	else:
		if not plan.get("ids") is Array or not plan.get("slots") is Array: return "奖励缓存结构无效。"
		var id_key: String = "skill_id" if name == "reward_model" else ("card_id" if name == "card_reward_model" else "trait_id")
		var seen: Dictionary = {}
		for id: Variant in plan.ids:
			if not id is String or seen.has(id): return "奖励候选 ID 无效或重复。"
			var resource: Resource = Skills.get_skill(id) if id_key == "skill_id" else (Cards.get_card(id) if id_key == "card_id" else Traits.get_trait(id))
			if resource == null: return "奖励候选引用未知资源。"
			seen[id] = true
		for slot: Variant in plan.slots:
			if not slot is Dictionary or not slot.get(id_key) is String or not seen.has(slot[id_key]): return "奖励槽位与 ID 列表不一致。"
	return ""


static func _individual_events(data: Dictionary, state: RefCounted, rooms: Dictionary, members: Dictionary) -> String:
	var record: Script = preload("res://meta/persistent_dog_record.gd")
	var missing: Variant = state.content_snapshot().get("missing_dogs", {})
	if not missing is Dictionary: return "失踪伙伴权限快照无效。"
	for id: Variant in missing:
		if not id is String or not missing[id] is Dictionary or not record.validate(missing[id]).is_empty(): return "失踪伙伴快照包含无效个体。"
		if missing[id].persistent_dog_id != id or missing[id].life_status != "MISSING": return "找回候选必须是原失踪个体。"
	var plans: Dictionary = data.event_model.offers_cache
	for node: Variant in plans:
		var plan: Dictionary = plans[node]
		if not plan.has("missing_dog_id") and not plan.has("missing_receipt_id"):
			if plan.get("choices", []).any(func(choice: Dictionary) -> bool: return choice.id == "FIND_MISSING"): return "找回选项缺少固定个体候选。"
			continue
		var id: Variant = plan.get("missing_dog_id")
		if not id is String or not missing.has(id) or not rooms.has(node) or rooms[node].node_type != RouteNode.NodeType.EVENT or plan.node_id != node: return "找回候选不属于真实事件房间。"
		if not plan.get("missing_receipt_id") is String or plan.missing_receipt_id != missing[id].missing_record.receipt_id: return "找回候选失踪凭证不一致。"
		if not rooms[node].visited or state.party_members.any(func(member: RefCounted) -> bool: return member.persistent_dog_id == id): return "找回候选必须来自已访问事件且不在当前队伍档案中。"
		var choices: Array = plan.choices.filter(func(choice: Dictionary) -> bool: return choice.id == "FIND_MISSING")
		if choices.size() != 1: return "找回事件选项缺失或重复。"
		var choice_fields: Dictionary = {"id": TYPE_STRING, "title": TYPE_STRING, "description": TYPE_STRING, "food_result": TYPE_INT, "currency_result": TYPE_INT, "stress_result": TYPE_INT}
		if not Fields.shape(choices[0], choice_fields, "找回选项").is_empty() or choices[0].food_result != 0 or choices[0].currency_result != 0 or choices[0].stress_result != 0: return "找回选项不能包含额外效果或未知字段。"
		if state.event_offer_history.filter(func(row: Dictionary) -> bool: return row.node_id == node and row.plan == plan).size() != 1: return "找回缓存必须与唯一事件候选历史完全一致。"
	var recovered: Dictionary = {}
	for action: Dictionary in state.event_history:
		if not action.has("missing_recovery") and action.get("choice_id") != "FIND_MISSING": continue
		if not Fields.shape(action, RECOVERY_FIELDS, "找回事件结果").is_empty(): return "找回事件结果字段缺失、未知或类型错误。"
		var recovery: Variant = action.get("missing_recovery")
		if not Fields.shape(recovery, {"persistent_dog_id": TYPE_STRING, "missing_receipt_id": TYPE_STRING, "receipt_id": TYPE_STRING}, "找回事件凭证").is_empty(): return "找回事件记录字段无效。"
		var plan: Dictionary = plans.get(action.get("node_id", ""), {})
		if plan.is_empty() or action.get("type") != "EVENT" or action.get("choice_id") != "FIND_MISSING" or recovery.persistent_dog_id != plan.get("missing_dog_id") or recovery.missing_receipt_id != plan.get("missing_receipt_id"): return "找回记录与实际固定事件不一致。"
		if action.get("event_id") != plan.id or action.get("event_seed") != plan.seed or action.get("event_title") != plan.title or action.get("layer_index") != rooms[action.node_id].layer_index: return "找回结果与缓存事件身份或种子不一致。"
		var receipt: String = "FIND:" + state.individual_run_token + ":" + str(action.node_id)
		if recovery.receipt_id != receipt or recovered.has(recovery.persistent_dog_id): return "找回凭证无效或同一个体重复找回。"
		if action.get("food_before") != action.get("food_after") or action.get("currency_before") != action.get("currency_after") or action.has("injury_change"): return "找回伙伴不能同时取得资源或治疗伤势。"
		if not action.get("member_changes") is Array: return "找回成员状态记录无效。"
		for change: Variant in action.member_changes:
			if not change is Dictionary or not members.has(change.get("run_member_id", "")) or change.get("hp_before") != change.get("hp_after") or change.get("stress_before") != change.get("stress_after"): return "找回伙伴不能改变当前成员生命或压力。"
		recovered[recovery.persistent_dog_id] = true
	for action: Dictionary in state.rest_history:
		if not action.has("attribute_observation") and action.get("option_id") != "OBSERVE_COMPANION": continue
		if not Fields.shape(action, OBSERVATION_FIELDS, "观察伙伴结果").is_empty(): return "观察伙伴结果字段缺失、未知或类型错误。"
		var member: RefCounted = members.get(action.get("run_member_id", ""))
		var node: String = str(action.get("node_id", ""))
		if member == null or not rooms.has(node) or rooms[node].node_type != RouteNode.NodeType.REST: return "观察伙伴缺少真实营地和成员。"
		if action.get("type") != "REST" or action.get("option_id") != "OBSERVE_COMPANION" or action.get("room_type") != "CAMP" or not rooms[node].visited or action.get("layer_index") != rooms[node].layer_index: return "观察伙伴必须对应真实已访问营地行动。"
		if state.rest_history.filter(func(row: Dictionary) -> bool: return row.get("node_id") == node).size() != 1: return "同一营地不能记录多次主要行动。"
		var observation: Variant = action.get("attribute_observation")
		if not Fields.shape(observation, {"persistent_dog_id": TYPE_STRING, "receipt_id": TYPE_STRING, "reveal_mask": TYPE_INT}, "观察伙伴凭证").is_empty() or observation.persistent_dog_id != member.persistent_dog_id: return "观察伙伴个体凭证无效。"
		if observation.receipt_id != "CAMP:" + state.individual_run_token + ":" + node + ":" + member.run_member_id: return "观察伙伴凭证与冒险节点不一致。"
		var dog: Dictionary = member.persistent_dog_snapshot
		if observation.reveal_mask not in [1, 2, 3] or (observation.reveal_mask & dog.reveal_mask) != observation.reveal_mask or not dog.observation_receipts.has(observation.receipt_id): return "观察伙伴揭示状态与永久个体凭证不一致。"
		if action.get("hp_restored") != 0 or action.get("stress_removed") != 0 or action.has("injury_change") or not action.get("food_before") is int or action.food_before != action.get("food_after") or action.get("food_gained") != 0: return "观察伙伴不能同时恢复状态或获取资源。"
		var changes: Variant = action.get("member_changes")
		if not changes is Array or changes.size() != 1 or not changes[0] is Dictionary: return "观察伙伴只能记录一名真实参与成员。"
		var change: Dictionary = changes[0]
		var change_fields: Dictionary = {"run_member_id": TYPE_STRING, "display_name": TYPE_STRING, "hp_before": TYPE_INT, "hp_after": TYPE_INT, "stress_before": TYPE_INT, "stress_after": TYPE_INT, "hp_restored": TYPE_INT, "stress_removed": TYPE_INT}
		if not Fields.shape(change, change_fields, "观察伙伴成员状态").is_empty() or change.run_member_id != member.run_member_id or change.hp_before != change.hp_after or change.stress_before != change.stress_after or change.hp_restored != 0 or change.stress_removed != 0: return "观察伙伴不能伪造治疗或减压。"
	for pair: Array in [["rest_model", "attribute_observation", state.rest_history], ["event_model", "missing_recovery", state.event_history]]:
		var model: Dictionary = data[pair[0]]
		var change: Dictionary = model.last_change
		if change.has(pair[1]) and not pair[2].has(change): return "个体房间模型结果与已提交历史不一致。"
		var matches: Array = pair[2].filter(func(row: Dictionary) -> bool: return row.get("node_id") == model.node_id and row.has(pair[1]))
		if not matches.is_empty() and (not model.resolved or matches.size() != 1 or change != matches[0]): return "个体房间已提交结果不能删除字段或重新标记为未完成。"
	return ""

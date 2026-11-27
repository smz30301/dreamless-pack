extends RefCounted

const Fields = preload("res://run/run_save_fields.gd")
const Plans = preload("res://run/room_save_validator.gd")
const Opportunities = preload("res://run/recruitment_opportunity_model.gd")
const Seeds = preload("res://run/run_seed.gd")
const SOURCE_FIELDS: Dictionary = {"source_id": TYPE_STRING, "source_type": TYPE_STRING, "chapter_id": TYPE_INT,
	"node_id": TYPE_STRING, "candidate_seed": TYPE_INT, "candidate_cache": TYPE_DICTIONARY,
	"eligibility": TYPE_BOOL, "cost": TYPE_DICTIONARY, "completed": TYPE_BOOL,
	"recruitment_result": TYPE_DICTIONARY, "started": TYPE_BOOL, "rescue_result": TYPE_DICTIONARY}
const RESCUE_FIELDS: Dictionary = {"source_id": TYPE_STRING, "template_id": TYPE_STRING, "objective": TYPE_STRING,
	"target_hex": TYPE_VECTOR2I, "guard_ids": TYPE_ARRAY, "completed": TYPE_BOOL, "succeeded": TYPE_BOOL}


static func validate(data: Dictionary, state: RefCounted) -> String:
	if state.survival_rules_version < 3:
		return "旧规则不能携带多来源招募。" if not state.recruit_opportunities.is_empty() or not state.active_recruitment_source.is_empty() else ""
	var rooms: Dictionary = state.campaign.all_rooms()
	var expected: Dictionary = {}
	for chapter: RefCounted in state.campaign.chapters.values():
		for node: RefCounted in chapter.graph.nodes.values():
			var kind: String = {4: "RESCUE", 5: "EVENT", 6: "SHOP"}.get(node.node_type, "")
			if kind.is_empty(): continue
			var id: String = data.campaign_id + ":" + node.node_id + ":" + kind
			if node.preview_data.get("opportunity_id") != id or node.preview_data.get("opportunity_type") != kind: return "地图招募来源标记不一致。"
			expected[id] = {"node": node, "kind": kind, "chapter": chapter.chapter_index}
	if state.recruit_opportunities.size() != expected.size(): return "招募来源集合不完整。"
	var histories: Dictionary = {}
	for row: Dictionary in state.recruitment_history:
		if not row.get("source_id") is String or histories.has(row.source_id): return "招募历史缺少来源或重复。"
		histories[row.source_id] = row
	var offers: Dictionary = {}
	for row: Dictionary in state.recruit_offer_history:
		if not row.get("source_id") is String or offers.has(row.source_id): return "招募候选历史来源重复。"
		offers[row.source_id] = row
	for key: Variant in state.recruit_opportunities:
		if not key is String or not expected.has(key): return "未知招募来源。"
		var source: Variant = state.recruit_opportunities[key]
		var error := Fields.shape(source, SOURCE_FIELDS, "recruitment_source")
		if not error.is_empty(): return error
		var spec: Dictionary = expected[key]
		if source.source_id != key or source.source_type != spec.kind or source.chapter_id != spec.chapter or source.node_id != spec.node.node_id: return "招募来源身份不一致。"
		var expected_seed := Opportunities.candidate_seed(state.run_seed, source.chapter_id, source.node_id, source.source_type)
		var legacy_seed := Seeds.campaign_domain_seed("RECRUIT_OPPORTUNITY", state.run_seed, source.chapter_id, key)
		# Previously committed source caches retain their original deterministic domain.
		if source.candidate_seed not in [expected_seed, legacy_seed]: return "招募来源种子不一致。"
		error = Fields.shape(source.cost, {"food": TYPE_INT, "currency": TYPE_INT}, "recruitment_cost")
		if not error.is_empty(): return error
		if source.cost != Opportunities.COSTS[spec.kind]: return "招募费用与来源规则不一致。"
		if not source.candidate_cache.is_empty():
			error = Fields.shape(source.candidate_cache, {"seed": TYPE_INT, "candidates": TYPE_ARRAY, "error": TYPE_STRING}, "source_plan")
			if not error.is_empty(): return error
			error = Plans._plan(source.candidate_cache, "recruitment_model")
			if not error.is_empty(): return error
			if not source.started or source.candidate_cache.seed != source.candidate_seed: return "招募候选缓存未启动或种子不一致。"
			if source.candidate_cache.error.is_empty() and source.candidate_cache.candidates.size() != (1 if spec.kind == "RESCUE" else 3): return "招募候选数量无效。"
			for candidate: Dictionary in source.candidate_cache.candidates:
				var candidate_shape := {"candidate_id": TYPE_STRING, "template_id": TYPE_STRING, "display_name": TYPE_STRING,
					"stats_snapshot": TYPE_DICTIONARY, "active_skill_ids": TYPE_ARRAY, "trait_id": TYPE_STRING, "synergy_tags": TYPE_ARRAY,
					"recruit_seed": TYPE_INT, "build_description": TYPE_STRING, "build_diagnostics": TYPE_DICTIONARY}
				if state.uses_individuals(): candidate_shape["persistent_dog"] = TYPE_DICTIONARY
				error = Fields.shape(candidate, candidate_shape, "source_candidate")
				if not error.is_empty(): return error
				var slot: int = source.candidate_cache.candidates.find(candidate)
				if candidate.recruit_seed != source.candidate_seed or candidate.candidate_id != "%s_G0_C%d" % [key, slot]: return "候选身份与来源种子不一致。"
				for id: String in candidate.active_skill_ids:
					if not id.is_empty() and state.skill_pool_snapshot() != null and not state.skill_pool_snapshot().has(id): return "招募候选包含未授权技能。"
				if state.trait_pool_snapshot() != null and not state.trait_pool_snapshot().has(candidate.trait_id): return "招募候选包含未授权特质。"
		if offers.has(key):
			if offers[key].node_id != source.node_id or offers[key].get("source_type") != spec.kind or offers[key].plan != source.candidate_cache: return "候选历史与来源缓存不一致。"
			if data.models.recruitment_model.offers_cache.get(key) != source.candidate_cache: return "招募模型与来源缓存不一致。"
		if source.started and source.candidate_cache.is_empty(): return "已启动招募来源缺少候选。"
		if source.started and source.eligibility and not offers.has(key): return "已开启招募确认缺少原候选历史。"
		if spec.kind == "RESCUE":
			error = _rescue_result(source, state)
			if not error.is_empty(): return error
		elif not source.eligibility or not source.rescue_result.is_empty(): return "非救援来源资格无效。"
		var receipt: String = "COMPANION:" + key
		if source.completed and source.recruitment_result.get("type") != "RESCUE_FAILED":
			if not source.started or not source.eligibility or not histories.has(key) or histories[key] != source.recruitment_result: return "招募完成记录与历史不一致。"
			var row: Dictionary = source.recruitment_result
			var shape := {"type": TYPE_STRING, "node_id": TYPE_STRING, "layer_index": TYPE_INT,
				"after_battle": TYPE_INT, "run_member_id": TYPE_STRING, "candidate_id": TYPE_STRING,
				"candidate": TYPE_DICTIONARY, "recruit_seed": TYPE_INT, "living_count_after": TYPE_INT,
				"source_id": TYPE_STRING, "source_type": TYPE_STRING, "cost": TYPE_DICTIONARY}
			if row.get("type") == "REPLACE": shape.merge({"dismissed_member_id": TYPE_STRING, "dismissed_member": TYPE_DICTIONARY})
			error = Fields.shape(row, shape, "recruitment_result")
			if not error.is_empty(): return error
			if row.get("source_type") != spec.kind or row.get("node_id") != source.node_id or row.get("recruit_seed") != source.candidate_seed: return "招募事务来源不一致。"
			if row.get("type") not in ["RECRUIT", "REPLACE", "SKIP"]: return "未知招募事务。"
			var accepted: bool = row.type != "SKIP"
			if row.get("cost") != (source.cost if accepted else {"food": 0, "currency": 0}) or state.supply.receipts.has(receipt) != accepted: return "招募费用与付款凭证不一致。"
			if accepted:
				var candidate: Dictionary = row.get("candidate", {})
				if not source.candidate_cache.candidates.has(candidate) or row.get("candidate_id") != candidate.get("candidate_id"): return "已接受成员不在原候选中。"
				var member: RefCounted
				for entry: RefCounted in state.party_members:
					if entry.run_member_id == row.get("run_member_id"): member = entry; break
				if member == null or member.template_id != candidate.template_id or member.source_node_id != source.node_id or member.source != spec.kind: return "招募成员与事务记录不一致。"
				if state.uses_individuals():
					if member.persistent_dog_id != candidate.get("persistent_dog", {}).get("persistent_dog_id") or member.stats_snapshot != candidate.stats_snapshot or member.display_name != candidate.display_name: return "招募永久个体与原候选不一致。"
				if row.type == "REPLACE":
					var dismissed: RefCounted
					for entry: RefCounted in state.party_members:
						if entry.run_member_id == row.get("dismissed_member_id"): dismissed = entry; break
					if dismissed == null or dismissed.is_active or dismissed.departure_reason != "DISMISSED" or dismissed.run_member_id == member.run_member_id: return "替换记录缺少真实离队成员。"
				for ledger_name: String in ["food_history", "currency_expenses"]:
					var ledger: Array = state.supply.get(ledger_name)
					var required: bool = source.cost.food > 0 if ledger_name == "food_history" else source.cost.currency > 0
					var count := 0
					for payment: Dictionary in ledger:
						if payment.get("receipt_id") != receipt: continue
						if payment.get("source") != "COMPANION_" + spec.kind or int(payment.get("food_before", -1)) - int(payment.get("food_after", -1)) != source.cost.food or int(payment.get("currency_before", -1)) - int(payment.get("currency_after", -1)) != source.cost.currency: return "招募付款流水无效。"
						count += 1
					if count != (1 if required else 0): return "招募付款流水缺失或重复。"
		elif histories.has(key) or state.supply.receipts.has(receipt) or (not source.completed and not source.recruitment_result.is_empty()): return "未完成招募不能携带结果或付款。"
	for id: String in histories:
		if not expected.has(id): return "招募历史引用未知来源。"
	for id: String in offers:
		if not expected.has(id): return "招募候选引用未知来源。"
	for receipt: String in state.supply.receipts:
		if receipt.begins_with("COMPANION:"):
			var id := receipt.trim_prefix("COMPANION:")
			if not histories.has(id) or histories[id].get("type") not in ["RECRUIT", "REPLACE"]: return "同行付款缺少招募事务。"
	if not state.active_recruitment_source.is_empty():
		var source: Dictionary = state.recruit_opportunities.get(state.active_recruitment_source, {})
		if source.is_empty() or (state.run_phase != 14 and state.run_outcome == "IN_PROGRESS") or source.node_id != state.current_node_id or not source.started or not source.eligibility or not offers.has(source.source_id): return "活动招募来源与阶段不一致。"
		var model: Dictionary = data.models.recruitment_model
		if model.resolved != source.completed or (source.completed and model.last_change != source.recruitment_result): return "招募模型结果与来源不一致。"
	elif state.run_phase == 14: return "招募阶段缺少活动来源。"
	return ""


static func _rescue_result(source: Dictionary, state: RefCounted) -> String:
	if source.rescue_result.is_empty():
		return "未完成救援不能邀请或结算。" if source.eligibility or source.completed else ""
	var result: Dictionary = source.rescue_result
	var shape := RESCUE_FIELDS.duplicate()
	shape.target_hex = TYPE_ARRAY
	var error := Fields.shape(result, shape, "rescue_result")
	if not error.is_empty(): return error
	if result.source_id != source.source_id or result.objective != "DEFEAT_GUARDS" or not result.completed or result.succeeded != source.eligibility: return "救援目标结果无效。"
	var candidates: Array = source.candidate_cache.get("candidates", [])
	if not source.started or result.template_id != (candidates[0].template_id if not candidates.is_empty() else "DOG_A"): return "救援角色与候选不一致。"
	if result.target_hex.size() != 2 or not result.target_hex[0] is int or not result.target_hex[1] is int or result.guard_ids.is_empty(): return "救援目标坐标或守卫集合无效。"
	var seen: Dictionary = {}
	for id: Variant in result.guard_ids:
		if not id is String or id.is_empty() or seen.has(id): return "救援目标守卫身份无效。"
		seen[id] = true
	var found := false
	for battle: Dictionary in state.completed_battles:
		if battle.get("rescue_result") == result and battle.get("node_id") == source.node_id and (battle.get("result_type") == "VICTORY") == result.succeeded: found = true
	if not found: return "救援来源缺少真实战斗结果凭证。"
	if not result.succeeded and (not source.completed or source.recruitment_result != {"type": "RESCUE_FAILED"}): return "救援失败不能产生招募事务。"
	return ""


static func battle_context(data: Dictionary, state: RefCounted, cells: Dictionary) -> String:
	var context: Dictionary = data.state.rescue_context
	if not state.is_rescue_node(state.route_graph.get_node(state.current_node_id)):
		return "普通战斗不能携带救援目标。" if not context.is_empty() else ""
	var error := Fields.shape(context, RESCUE_FIELDS, "rescue_context")
	if not error.is_empty(): return error
	var source: Dictionary = Opportunities.current(state)
	if source.is_empty() or not source.started or source.completed or source.eligibility or context.source_id != source.source_id: return "救援战斗来源无效。"
	var candidates: Array = source.candidate_cache.get("candidates", [])
	var template: String = candidates[0].template_id if not candidates.is_empty() else "DOG_A"
	if context.template_id != template or context.objective != "DEFEAT_GUARDS" or context.completed or context.succeeded or not cells.has(context.target_hex): return "救援目标身份或位置无效。"
	var guards: Array = []
	for unit: Dictionary in data.units:
		if unit.kind == "ENEMY": guards.append(unit.id)
	if context.guard_ids.size() != guards.size() or guards.is_empty(): return "救援守卫集合不完整。"
	var seen: Dictionary = {}
	for id: Variant in context.guard_ids:
		if not id is String or not guards.has(id) or seen.has(id): return "救援守卫身份无效或重复。"
		seen[id] = true
	return ""

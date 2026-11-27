extends RefCounted

const Seeds = preload("res://run/run_seed.gd")
const Generator = preload("res://run/recruit_build_generator.gd")
const Room = preload("res://run/run_route_node_data.gd")
const Chapters = preload("res://run/chapter_config.gd")
const Encounters = preload("res://encounters/encounter_manager.gd")
const COSTS: Dictionary = {"RESCUE": {"food": 0, "currency": 0}, "EVENT": {"food": 2, "currency": 0}, "SHOP": {"food": 0, "currency": 5}}


static func decorate(state: RefCounted, campaign_id: String) -> void:
	if state.survival_rules_version < 3 or state.campaign == null: return
	var chapter: int = state.campaign.current_chapter
	for node: RefCounted in state.route_graph.nodes.values():
		var source: String = {4: "RESCUE", 5: "EVENT", 6: "SHOP"}.get(node.node_type, "")
		if source.is_empty(): continue
		var id: String = campaign_id + ":" + node.node_id + ":" + source
		node.preview_data["opportunity_id"] = id
		node.preview_data["opportunity_type"] = source
		if not state.recruit_opportunities.has(id):
			state.recruit_opportunities[id] = {"source_id": id, "source_type": source, "chapter_id": chapter,
				"node_id": node.node_id, "candidate_seed": candidate_seed(state.run_seed, chapter, node.node_id, source),
				"candidate_cache": {}, "eligibility": source != "RESCUE", "cost": COSTS[source].duplicate(true),
				"completed": false, "recruitment_result": {}, "started": false, "rescue_result": {}}
		match source:
			"RESCUE":
				node.display_name = "求救声" if node.layer_index == 1 else "破损牢笼"
				node.payload_id = Chapters.ENCOUNTER_POOLS[chapter][0]
				var definition: Resource
				for encounter: Resource in Encounters.ENCOUNTERS:
					if encounter.encounter_id == node.payload_id: definition = encounter; break
				if definition == null: continue
				node.preview_data.merge(preload("res://run/run_route_graph_generator.gd")._battle_preview(definition), true)
				node.preview_data["description"] = "击败全部守卫，解救被困小狗；胜利后可邀请同行或放弃。失败不能邀请。"
				node.preview_data["rescue"] = true
			"EVENT":
				node.display_name = "陌生犬吠" if node.layer_index == 1 else "失联足迹"
				node.preview_data["description"] = "特殊遭遇；可提供2食物邀请同行，也可选择其他事件行动或离开。"
			"SHOP":
				node.display_name = "地下旅商"
				node.preview_data["description"] = "补给与医疗服务；也可支付5货币雇佣旅伴。最终确认才付款。"


static func candidate_seed(run_seed: int, chapter: int, node_id: String, source_type: String) -> int:
	return Seeds.campaign_domain_seed("RECRUIT_OPPORTUNITY", run_seed, chapter, node_id + ":" + source_type)


static func current(state: RefCounted) -> Dictionary:
	var node: RefCounted = state.route_graph.get_node(state.current_node_id) if state.route_graph != null else null
	if node == null: return {}
	return state.recruit_opportunities.get(node.preview_data.get("opportunity_id", ""), {})


static func ensure_candidates(state: RefCounted, opportunity: Dictionary) -> Dictionary:
	if opportunity.is_empty(): return {}
	if opportunity.candidate_cache.is_empty():
		var generator := Generator.new(null, null, state.skill_pool_snapshot(), state.trait_pool_snapshot())
		opportunity.candidate_cache = generator.generate(state, opportunity.candidate_seed, opportunity.source_id, 0)
		if opportunity.source_type == "RESCUE" and not opportunity.candidate_cache.get("candidates", []).is_empty(): opportunity.candidate_cache.candidates = opportunity.candidate_cache.candidates.slice(0, 1)
	return opportunity.candidate_cache.duplicate(true)


static func can_pay(state: RefCounted, opportunity: Dictionary) -> bool:
	return not opportunity.is_empty() and opportunity.eligibility and not opportunity.completed and state.supply.can_spend("COMPANION:" + opportunity.source_id, opportunity.cost.food, opportunity.cost.currency)


static func context(state: RefCounted) -> Dictionary:
	if state.active_recruitment_source.is_empty(): return {}
	var opportunity: Dictionary = state.recruit_opportunities.get(state.active_recruitment_source, {})
	if opportunity.is_empty(): return {}
	return {"title": {"RESCUE": "获救的旅伴", "EVENT": "陌生犬吠 · 邀请同行", "SHOP": "地下旅商 · 雇佣旅伴"}[opportunity.source_type],
		"description": "现有%d食物 / %d货币；确认消耗%d食物 / %d货币。取消不扣费，候选保持不变。" % [state.supply.food, state.supply.currency, opportunity.cost.food, opportunity.cost.currency], "affordable": can_pay(state, opportunity)}

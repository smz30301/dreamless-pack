extends RefCounted

const Catalog = preload("res://traits/trait_catalog.gd")
const TraitData = preload("res://traits/trait_data.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const OFFER_SIZE: int = 3
const COMPLEMENT: String = "COMPLEMENT"
const BRIDGE: String = "BRIDGE"
const WILDCARD: String = "WILDCARD"


static func plan(candidate_pool: Array, build_context: Array, seed: int, current_trait_id: String, recipient_id: String) -> Dictionary:
	var rejected := {"invalid": 0, "unknown": 0, "scope": 0, "equipped": 0, "duplicate": 0}
	var candidates: Dictionary = {}
	for candidate: Variant in candidate_pool:
		var definition := _canonical_candidate(candidate, rejected)
		if definition == null:
			continue
		if definition.trait_id == current_trait_id:
			rejected.equipped += 1
			continue
		if candidates.has(definition.trait_id):
			rejected.duplicate += 1
			continue
		candidates[definition.trait_id] = definition
	var remaining: Array[String] = []
	remaining.assign(candidates.keys())
	remaining.sort()
	var relations: Dictionary = {}
	for id: String in remaining:
		relations[id] = Synergy.compare(Synergy.describe_trait(id, recipient_id), build_context)
	var result: Dictionary = {
		"seed": seed, "ids": [], "trait_ids": [], "slots": [],
		"recipient_id": recipient_id, "current_trait_id": current_trait_id,
		"legal_candidate_count": remaining.size(),
		"complement_available_count": _role_candidates(remaining, relations, COMPLEMENT).size(),
		"bridge_available_count": _role_candidates(remaining, relations, BRIDGE).size(),
		"insufficient_candidates": remaining.size() < OFFER_SIZE,
		"rejected_counts": rejected,
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ids: Array[String] = []
	var slots: Array[Dictionary] = []
	for slot_index: int in mini(OFFER_SIZE, remaining.size()):
		var requested_role: String = [COMPLEMENT, BRIDGE, WILDCARD][slot_index]
		var selected_role := requested_role
		var eligible := _role_candidates(remaining, relations, requested_role)
		if requested_role == COMPLEMENT and eligible.is_empty():
			selected_role = BRIDGE
			eligible = _role_candidates(remaining, relations, BRIDGE)
		if eligible.is_empty():
			selected_role = WILDCARD
			eligible.assign(remaining)
		var id: String = eligible[rng.randi_range(0, eligible.size() - 1)]
		var definition: TraitData = candidates[id] as TraitData
		var relation: Dictionary = relations[id]
		ids.append(id)
		slots.append({
			"slot": slot_index, "id": id, "trait_id": id, "display_name": definition.display_name,
			"family": definition.trait_family, "requested_role": requested_role, "selected_role": selected_role,
			"matching_pairs": relation.get("matching_pairs", []).duplicate(true),
			"matching_tags": relation.get("matching_tags", []).duplicate(),
			"shared_packages": relation.get("shared_packages", []).duplicate(),
			"introduced_tags": relation.get("introduced_tags", []).duplicate(),
			"fallback": requested_role != selected_role, "reason": _reason(requested_role, selected_role),
		})
		remaining.erase(id)
	result.ids = ids
	result.trait_ids = ids.duplicate()
	result.slots = slots
	return result


static func _canonical_candidate(candidate: Variant, rejected: Dictionary) -> TraitData:
	var id: String = ""
	if candidate is TraitData:
		if candidate.availability_scope != TraitData.AvailabilityScope.NORMAL_LIBRARY:
			rejected.scope += 1
			return null
		id = candidate.trait_id
	elif typeof(candidate) in [TYPE_STRING, TYPE_STRING_NAME]:
		id = String(candidate)
		var raw := Catalog.get_trait(id)
		if raw != null and raw.availability_scope != TraitData.AvailabilityScope.NORMAL_LIBRARY:
			rejected.scope += 1
			return null
	else:
		rejected.invalid += 1
		return null
	var definition := Catalog.get_trait(id)
	if not Catalog.is_equippable(definition):
		rejected.unknown += 1
		return null
	return definition


static func _role_candidates(ids: Array[String], relations: Dictionary, role: String) -> Array[String]:
	var eligible: Array[String] = []
	for id: String in ids:
		var relation: Dictionary = relations[id]
		if role == WILDCARD or bool(relation.get("is_complement" if role == COMPLEMENT else "is_bridge", false)):
			eligible.append(id)
	return eligible


static func _reason(requested_role: String, selected_role: String) -> String:
	var facts: Dictionary = {
		COMPLEMENT: "与该成员技能、特质或共享牌库存在真实的供给和利用关系。",
		BRIDGE: "共享协同包，同时引入该成员构筑尚未具备的机制。",
		WILDCARD: "从剩余正式特质中抽取，保留其他可选方向。",
	}
	if requested_role == selected_role:
		return facts[selected_role]
	if selected_role == BRIDGE:
		return "无可用补全候选，改为桥接：" + String(facts[selected_role])
	return ("无可用补全或桥接候选，改为自由选项：" if requested_role == COMPLEMENT else "无可用桥接候选，改为自由选项：") + String(facts[selected_role])

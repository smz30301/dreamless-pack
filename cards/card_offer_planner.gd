extends RefCounted

const Catalog = preload("res://cards/card_catalog.gd")
const CardData = preload("res://cards/card_data.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const OFFER_SIZE: int = 3
const COMPLEMENT: String = "COMPLEMENT"
const BRIDGE: String = "BRIDGE"
const WILDCARD: String = "WILDCARD"


static func plan(candidate_pool: Array, build_context: Array, seed: int, deck_ids: Array, max_copies: int = 3) -> Dictionary:
	var rejected := {"invalid": 0, "unknown": 0, "test_only": 0, "duplicate": 0, "copy_cap": 0}
	var candidates: Dictionary = {}
	for candidate: Variant in candidate_pool:
		var definition := _canonical_candidate(candidate, rejected)
		if definition == null:
			continue
		if deck_ids.count(definition.id) >= max_copies:
			rejected.copy_cap += 1
			continue
		if candidates.has(definition.id):
			rejected.duplicate += 1
			continue
		candidates[definition.id] = definition
	var remaining: Array[String] = []
	remaining.assign(candidates.keys())
	remaining.sort()
	var relations: Dictionary = {}
	for id: String in remaining:
		relations[id] = Synergy.compare(Synergy.describe_card(id), build_context)
	var result: Dictionary = {
		"seed": seed, "ids": [], "card_ids": [], "slots": [],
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
		var definition: CardData = candidates[id] as CardData
		var relation: Dictionary = relations[id]
		ids.append(id)
		slots.append({
			"slot": slot_index, "id": id, "card_id": id, "display_name": definition.display_name,
			"requested_role": requested_role, "selected_role": selected_role,
			"matching_pairs": relation.get("matching_pairs", []).duplicate(true),
			"matching_tags": relation.get("matching_tags", []).duplicate(),
			"shared_packages": relation.get("shared_packages", []).duplicate(),
			"introduced_tags": relation.get("introduced_tags", []).duplicate(),
			"fallback": requested_role != selected_role, "reason": _reason(requested_role, selected_role),
		})
		remaining.erase(id)
	result.ids = ids
	result.card_ids = ids.duplicate()
	result.slots = slots
	return result


static func _canonical_candidate(candidate: Variant, rejected: Dictionary) -> CardData:
	var id: String = ""
	if candidate is CardData:
		id = candidate.id
	elif typeof(candidate) in [TYPE_STRING, TYPE_STRING_NAME]:
		id = String(candidate)
	else:
		rejected.invalid += 1
		return null
	if id == "leash_test":
		rejected.test_only += 1
		return null
	var definition := Catalog.get_card(id)
	if not Catalog.is_playable(definition):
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
		COMPLEMENT: "与当前全队构筑存在真实的供给和利用关系。",
		BRIDGE: "共享协同包，同时引入当前构筑尚未具备的机制。",
		WILDCARD: "从剩余正式卡牌中抽取，保留其他可选方向。",
	}
	if requested_role == selected_role:
		return facts[selected_role]
	if selected_role == BRIDGE:
		return "无可用补全候选，改为桥接：" + String(facts[selected_role])
	return ("无可用补全或桥接候选，改为自由选项：" if requested_role == COMPLEMENT else "无可用桥接候选，改为自由选项：") + String(facts[selected_role])

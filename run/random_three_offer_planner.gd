extends RefCounted

const OfferMode = preload("res://run/reward_offer_mode.gd")
const Skills = preload("res://skills/skill_catalog.gd")
const SkillData = preload("res://skills/skill_data.gd")
const Access = preload("res://skills/skill_pool_access.gd")
const Cards = preload("res://cards/card_catalog.gd")
const CardData = preload("res://cards/card_data.gd")
const OFFER_SIZE: int = 3
const RANDOM: String = "RANDOM"


static func plan_skills(pool: Array, equipped: Array, seed: int, permissions: Variant = null) -> Dictionary:
	if permissions != null: pool = Access.filter_pool(pool, permissions)
	var build_ids: Array[String] = []
	for candidate: Variant in equipped:
		if typeof(candidate) not in [TYPE_STRING, TYPE_STRING_NAME]: continue
		var id := String(candidate)
		if Skills.is_equippable(Skills.SKILLS.get(id) as SkillData) and not build_ids.has(id):
			build_ids.append(id)
	build_ids.sort()
	var rejected := {"invalid": 0, "unknown": 0, "scope": 0, "equipped": 0, "duplicate": 0}
	var candidates: Dictionary = {}
	for candidate: Variant in pool:
		var definition := _skill_candidate(candidate, rejected)
		if definition == null: continue
		if build_ids.has(definition.id):
			rejected.equipped += 1
			continue
		if candidates.has(definition.id):
			rejected.duplicate += 1
			continue
		candidates[definition.id] = definition
	var ids := sample_ids(candidates.keys(), seed)
	var slots: Array[Dictionary] = []
	for index: int in ids.size():
		var skill: SkillData = candidates[ids[index]] as SkillData
		var slot := _slot(index, skill.id, skill.display_name)
		slot["skill_id"] = skill.id
		slot["family"] = skill.skill_family
		slots.append(slot)
	var result := _plan(seed, ids, slots, candidates.size(), rejected)
	result["skill_ids"] = ids.duplicate()
	result["build_skill_ids"] = build_ids
	return result


static func plan_cards(pool: Array, deck_ids: Array, seed: int, max_copies: int = 3) -> Dictionary:
	var rejected := {"invalid": 0, "unknown": 0, "test_only": 0, "duplicate": 0, "copy_cap": 0}
	var candidates: Dictionary = {}
	for candidate: Variant in pool:
		var definition := _card_candidate(candidate, rejected)
		if definition == null: continue
		if deck_ids.count(definition.id) >= max_copies:
			rejected.copy_cap += 1
			continue
		if candidates.has(definition.id):
			rejected.duplicate += 1
			continue
		candidates[definition.id] = definition
	var ids := sample_ids(candidates.keys(), seed)
	var slots: Array[Dictionary] = []
	for index: int in ids.size():
		var card: CardData = candidates[ids[index]] as CardData
		var slot := _slot(index, card.id, card.display_name)
		slot["card_id"] = card.id
		slots.append(slot)
	var result := _plan(seed, ids, slots, candidates.size(), rejected)
	result["card_ids"] = ids.duplicate()
	return result


static func sample_ids(candidate_ids: Array, seed: int, count: int = OFFER_SIZE) -> Array[String]:
	var remaining: Array[String] = []
	for candidate: Variant in candidate_ids:
		if typeof(candidate) not in [TYPE_STRING, TYPE_STRING_NAME]: continue
		var id := String(candidate)
		if not id.is_empty() and not remaining.has(id): remaining.append(id)
	remaining.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ids: Array[String] = []
	for index: int in mini(clampi(count, 0, OFFER_SIZE), remaining.size()):
		var selected := rng.randi_range(0, remaining.size() - 1)
		ids.append(remaining[selected])
		remaining.remove_at(selected)
	return ids


static func _skill_candidate(candidate: Variant, rejected: Dictionary) -> SkillData:
	var id := ""
	if candidate is SkillData:
		if candidate.availability_scope != SkillData.AvailabilityScope.NORMAL_LIBRARY or candidate.sandbox_only:
			rejected.scope += 1
			return null
		id = candidate.id
	elif typeof(candidate) in [TYPE_STRING, TYPE_STRING_NAME]:
		id = String(candidate)
		var raw := Skills.get_skill(id)
		if raw != null and (raw.availability_scope != SkillData.AvailabilityScope.NORMAL_LIBRARY or raw.sandbox_only):
			rejected.scope += 1
			return null
	else:
		rejected.invalid += 1
		return null
	var definition: SkillData = Skills.SKILLS.get(id) as SkillData
	if not Skills.is_equippable(definition):
		rejected.unknown += 1
		return null
	return definition


static func _card_candidate(candidate: Variant, rejected: Dictionary) -> CardData:
	var id := ""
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
	var definition := Cards.get_card(id)
	if not Cards.is_playable(definition):
		rejected.unknown += 1
		return null
	return definition


static func _plan(seed: int, ids: Array[String], slots: Array[Dictionary], legal_count: int, rejected: Dictionary) -> Dictionary:
	# 保留旧计划字段；随机模式不计算联动可用数量，不能将零值解释为不存在联动。
	return {
		"seed": seed, "ids": ids, "slots": slots,
		"offer_mode": OfferMode.Mode.RANDOM_THREE, "synergy_evaluated": false,
		"legal_candidate_count": legal_count, "insufficient_candidates": legal_count < OFFER_SIZE,
		"complement_available_count": 0, "bridge_available_count": 0, "rejected_counts": rejected,
	}


static func _slot(index: int, id: String, display_name: String) -> Dictionary:
	return {
		"slot": index, "id": id, "display_name": display_name,
		"requested_role": RANDOM, "selected_role": RANDOM,
		"matching_tags": [], "matching_pairs": [], "shared_packages": [], "introduced_tags": [],
		"fallback": false, "reason": "", "synergy_evaluated": false,
	}

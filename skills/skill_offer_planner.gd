extends RefCounted

const Catalog = preload("res://skills/skill_catalog.gd")
const SkillData = preload("res://skills/skill_data.gd")
const Synergy = preload("res://skills/skill_synergy.gd")
const Access = preload("res://skills/skill_pool_access.gd")
const OFFER_SIZE: int = 3
const COMPLEMENT: String = "COMPLEMENT"
const BRIDGE: String = "BRIDGE"
const DIVERSITY: String = "DIVERSITY"
const WILDCARD: String = "WILDCARD"


# 候选仅来自传入的正式资源或 ID；Catalog 负责只读规范化，不补回缺失候选。
static func plan(candidate_pool: Array, current_skill_ids: Array, seed: int, permissions: Variant = null) -> Dictionary:
	if permissions != null: candidate_pool = Access.filter_pool(candidate_pool, permissions)
	var build := _build_definitions(current_skill_ids)
	var build_ids: Array[String] = []
	var family_counts: Dictionary = {}
	for skill: SkillData in build:
		build_ids.append(skill.id)
		family_counts[skill.skill_family] = int(family_counts.get(skill.skill_family, 0)) + 1
	var rejected := {"invalid": 0, "unknown": 0, "scope": 0, "equipped": 0, "duplicate": 0}
	var by_id: Dictionary = {}
	for candidate: Variant in candidate_pool:
		var definition := _canonical_candidate(candidate, rejected)
		if definition == null:
			continue
		if build_ids.has(definition.id):
			rejected.equipped += 1
			continue
		if by_id.has(definition.id):
			rejected.duplicate += 1
			continue
		by_id[definition.id] = definition
	var candidates: Array[SkillData] = []
	for skill: SkillData in by_id.values():
		candidates.append(skill)
	candidates.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.id < b.id)
	var result: Dictionary = {
		"seed": seed, "ids": [], "skill_ids": [], "slots": [],
		"build_skill_ids": build_ids, "legal_candidate_count": candidates.size(),
		"complement_available_count": _complements(candidates, build).size(),
		"bridge_available_count": _bridges(candidates, build).size(),
		"insufficient_candidates": candidates.size() < OFFER_SIZE,
		"rejected_counts": rejected,
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var remaining: Array[SkillData] = candidates.duplicate()
	var chosen_families: Array[int] = []
	var ids: Array[String] = []
	var slots: Array[Dictionary] = []
	for slot: int in mini(OFFER_SIZE, remaining.size()):
		var requested_role: String = DIVERSITY if build.is_empty() else [COMPLEMENT, BRIDGE, WILDCARD][slot]
		var selected_role: String = requested_role
		var eligible: Array[SkillData] = []
		if requested_role == COMPLEMENT:
			eligible = _complements(remaining, build)
			if eligible.is_empty():
				selected_role = BRIDGE
				eligible = _bridges(remaining, build)
		elif requested_role == BRIDGE:
			eligible = _bridges(remaining, build)
		if selected_role in [COMPLEMENT, BRIDGE, DIVERSITY] and eligible.is_empty():
			selected_role = DIVERSITY
			eligible = _diverse_candidates(remaining, family_counts, chosen_families)
		if eligible.is_empty():
			selected_role = WILDCARD
			eligible = remaining
		var selected: SkillData = _weighted_wildcard(eligible, family_counts, rng) if selected_role == WILDCARD else eligible[rng.randi_range(0, eligible.size() - 1)]
		ids.append(selected.id)
		chosen_families.append(selected.skill_family)
		slots.append(_slot_data(slot, requested_role, selected_role, selected, build))
		remaining.erase(selected)
	result["ids"] = ids
	result["skill_ids"] = ids.duplicate()
	result["slots"] = slots
	return result


static func offer(candidate_pool: Array, current_skill_ids: Array, seed: int) -> Array[String]:
	var result := plan(candidate_pool, current_skill_ids, seed)
	var ids: Array[String] = []
	ids.assign(result.ids)
	return ids


static func _canonical_candidate(candidate: Variant, rejected: Dictionary) -> SkillData:
	var id: String = ""
	if candidate is SkillData:
		if candidate.availability_scope != SkillData.AvailabilityScope.NORMAL_LIBRARY or candidate.sandbox_only:
			rejected.scope += 1
			return null
		id = candidate.id
	elif typeof(candidate) in [TYPE_STRING, TYPE_STRING_NAME]:
		id = String(candidate)
		var raw := Catalog.get_skill(id)
		if raw != null and (raw.availability_scope != SkillData.AvailabilityScope.NORMAL_LIBRARY or raw.sandbox_only):
			rejected.scope += 1
			return null
	else:
		rejected.invalid += 1
		return null
	var definition: SkillData = Catalog.SKILLS.get(id) as SkillData
	if definition == null or not Catalog.is_equippable(definition):
		rejected.unknown += 1
		return null
	return definition


static func _build_definitions(current_skill_ids: Array) -> Array[SkillData]:
	var by_id: Dictionary = {}
	for candidate: Variant in current_skill_ids:
		if typeof(candidate) not in [TYPE_STRING, TYPE_STRING_NAME]:
			continue
		var id := String(candidate)
		var definition: SkillData = Catalog.SKILLS.get(id) as SkillData
		if Catalog.is_equippable(definition):
			by_id[id] = definition
	var build: Array[SkillData] = []
	for skill: SkillData in by_id.values():
		build.append(skill)
	build.sort_custom(func(a: SkillData, b: SkillData) -> bool: return a.id < b.id)
	return build


static func _complements(candidates: Array[SkillData], build: Array[SkillData]) -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in candidates:
		if Synergy.is_complement(skill, build):
			result.append(skill)
	return result


static func _bridges(candidates: Array[SkillData], build: Array[SkillData]) -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in candidates:
		if Synergy.is_bridge(skill, build):
			result.append(skill)
	return result


static func _diverse_candidates(candidates: Array[SkillData], family_counts: Dictionary, chosen_families: Array[int]) -> Array[SkillData]:
	var result: Array[SkillData] = []
	for skill: SkillData in candidates:
		if not family_counts.has(skill.skill_family) and not chosen_families.has(skill.skill_family):
			result.append(skill)
	return result


# 所有剩余技能的权重至少为 1，低频 Family 只是偏好而不是硬性禁选。
static func _weighted_wildcard(candidates: Array[SkillData], family_counts: Dictionary, rng: RandomNumberGenerator) -> SkillData:
	var highest_frequency: int = 0
	for count: int in family_counts.values():
		highest_frequency = maxi(highest_frequency, count)
	var total_weight: int = 0
	for skill: SkillData in candidates:
		total_weight += highest_frequency - int(family_counts.get(skill.skill_family, 0)) + 1
	var ticket: int = rng.randi_range(1, total_weight)
	for skill: SkillData in candidates:
		ticket -= highest_frequency - int(family_counts.get(skill.skill_family, 0)) + 1
		if ticket <= 0:
			return skill
	return candidates[-1]


static func _slot_data(slot: int, requested_role: String, selected_role: String, skill: SkillData, build: Array[SkillData]) -> Dictionary:
	var matching_tags: Array[int] = []
	var shared_packages: Array[int] = []
	var matching_pairs: Array[Dictionary] = []
	for configured: SkillData in build:
		for reverse: bool in [false, true]:
			var setup: SkillData = skill if reverse else configured
			var payoff: SkillData = configured if reverse else skill
			var tags := Synergy.matching_tags(setup, payoff)
			if tags.is_empty():
				continue
			matching_pairs.append({"setup_skill_id": setup.id, "payoff_skill_id": payoff.id, "tags": tags})
			for tag: int in tags:
				if not matching_tags.has(tag):
					matching_tags.append(tag)
		for package: int in skill.package_tags:
			if configured.package_tags.has(package) and not shared_packages.has(package):
				shared_packages.append(package)
	matching_tags.sort()
	shared_packages.sort()
	var explanations: Dictionary = {
		COMPLEMENT: "与当前构筑存在真实的供给和利用联动。",
		BRIDGE: "共享协同包，并引入新的机制标签。",
		DIVERSITY: "补充当前构筑或本次选项中尚未出现的技能类别。",
		WILDCARD: "按构筑类别频次加权抽取，保留新方向。",
	}
	return {
		"slot": slot, "requested_role": requested_role, "selected_role": selected_role,
		"skill_id": skill.id, "display_name": skill.display_name, "family": skill.skill_family,
		"matching_tags": matching_tags, "matching_pairs": matching_pairs,
		"shared_packages": shared_packages, "introduced_tags": Synergy.introduced_tags(skill, build),
		"reason": explanations[selected_role],
	}

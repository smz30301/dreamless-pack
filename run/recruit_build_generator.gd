extends RefCounted

const Skills = preload("res://skills/skill_catalog.gd")
const Traits = preload("res://traits/trait_catalog.gd")
const Normal = preload("res://characters/normal_character_catalog.gd")
const Synergy = preload("res://run/run_offer_synergy.gd")
const Tags = preload("res://skills/skill_synergy_tag.gd")
const Packages = preload("res://skills/skill_synergy_package.gd")
const Candidate = preload("res://run/recruit_candidate_data.gd")
const Member = preload("res://run/run_party_member_state.gd")
const Access = preload("res://skills/skill_pool_access.gd")
const DogRecord = preload("res://meta/persistent_dog_record.gd")
const StatGenerator = preload("res://characters/normal_stat_generator.gd")
const ContentAccess = preload("res://meta/meta_content_catalog.gd")

var _descriptors: Dictionary = {}
var _pairs: Array[Dictionary] = []
var _traits: Array[String] = []


func _init(skill_pool: Variant = null, trait_pool: Variant = null, permissions: Variant = null, trait_permissions: Variant = null) -> void:
	if skill_pool == null: skill_pool = Skills.SKILLS.values()
	if permissions != null: skill_pool = Access.filter_pool(skill_pool, permissions)
	if trait_pool == null: trait_pool = Traits.TRAITS.values()
	if trait_permissions != null: trait_pool = ContentAccess.filter_pool("traits", trait_pool, trait_permissions)
	for value: Variant in skill_pool:
		if value is Skills.SkillData and Skills.is_equippable(value):
			_descriptors[value.id] = Synergy._describe_action(value, "SKILL", "RECRUIT")
	for value: Variant in trait_pool:
		if value is Traits.TraitData and Traits.is_equippable(value) and not _traits.has(value.trait_id): _traits.append(value.trait_id)
	_traits.sort()
	var ids: Array = _descriptors.keys()
	ids.sort()
	for first: int in ids.size():
		for second: int in range(first + 1, ids.size()):
			var comparison := Synergy.compare(_descriptors[ids[second]], [_descriptors[ids[first]]])
			_pairs.append({"ids": [ids[first], ids[second]], "internal_pairs": comparison.matching_pairs,
				"internal_tags": comparison.matching_tags, "shared_packages": comparison.shared_packages})


func generate(state: Variant, recruit_seed: int, node_id: String, generation_count: int) -> Dictionary:
	if state is RefCounted and state.has_method("trait_pool_snapshot") and state.trait_pool_snapshot() != null:
		var allowed_skills: Array = state.skill_pool_snapshot()
		var allowed_traits: Array = state.trait_pool_snapshot()
		if not _descriptors.keys().all(func(id: String) -> bool: return allowed_skills.has(id)) or not _traits.all(func(id: String) -> bool: return allowed_traits.has(id)):
			return new(Access.definitions(_descriptors.keys()), ContentAccess.filter_pool("traits", _traits, allowed_traits), allowed_skills, allowed_traits).generate(state, recruit_seed, node_id, generation_count)
	var plan := {"seed": recruit_seed, "candidates": [], "error": ""}
	if _pairs.is_empty() or _traits.is_empty():
		plan.error = "正式招募技能或特质候选不足，可跳过节点。"
		return plan
	var rng := RandomNumberGenerator.new()
	rng.seed = recruit_seed
	var templates: Array = Normal.CHARACTERS.keys()
	templates.sort()
	_shuffle(templates, rng)
	var context := Synergy.build_context(state)
	var cross_by_skill: Dictionary = {}
	for id: String in _descriptors:
		var relation := Synergy.compare(_descriptors[id], context)
		cross_by_skill[id] = relation.matching_pairs.filter(func(pair: Dictionary) -> bool:
			return pair.setup_member_id not in ["", "*"] and pair.payoff_member_id not in ["", "*"] and pair.setup_member_id != pair.payoff_member_id)
	var used: Array = []
	var used_packages: Array = []
	for slot: int in 3:
		var requested: String = ["INTERNAL", "TEAM", "EXPLORE"][slot]
		var dog: Dictionary = {}
		if state is RefCounted and state.has_method("uses_individuals") and state.uses_individuals():
			var candidate_id := "%s_G%d_C%d" % [node_id, generation_count, slot]
			var identity_domain: String = state.individual_run_token + "|" + candidate_id
			var dog_id := "DOG_RECRUIT_" + identity_domain.sha256_text().substr(0, 32)
			var stat_seed := StatGenerator.derive_seed(recruit_seed, "INDIVIDUAL_STATS|" + identity_domain)
			dog = DogRecord.create(templates[slot], dog_id, stat_seed, StatGenerator.derive_seed(recruit_seed, "INDIVIDUAL_VISUAL|" + identity_domain))
			if dog.is_empty():
				plan.error = "个体生成失败；候选未提交。"
				plan.candidates.clear()
				return plan
		var legal: Array = _pairs.filter(func(pair: Dictionary) -> bool: return not used.has(pair.ids))
		if legal.is_empty(): legal = _pairs.duplicate()
		var preferred: Array = []
		for pair: Dictionary in legal:
			if (slot == 0 and not pair.internal_pairs.is_empty()) or (slot == 1 and (not cross_by_skill[pair.ids[0]].is_empty() or not cross_by_skill[pair.ids[1]].is_empty())):
				preferred.append(pair)
		var selected_role := requested
		if slot < 2 and preferred.is_empty():
			preferred = legal.filter(func(pair: Dictionary) -> bool: return not pair.shared_packages.is_empty())
			selected_role = "PACKAGE" if not preferred.is_empty() else "LEGAL_RANDOM"
		if preferred.is_empty(): preferred = legal
		var diverse := preferred.filter(func(pair: Dictionary) -> bool:
			return pair.shared_packages.is_empty() or pair.shared_packages.any(func(package: int) -> bool: return not used_packages.has(package)))
		if not diverse.is_empty(): preferred = diverse
		# Keep every legal skill pair reachable; stat compatibility biases, never locks a breed to a role.
		if not dog.is_empty() and slot != 2:
			var compatible: Array = preferred.filter(func(pair: Dictionary) -> bool: return _stat_fit(pair.ids, dog.base_stats) >= 0.5)
			if not compatible.is_empty(): preferred = compatible
		var selected: Dictionary = preferred[rng.randi_range(0, preferred.size() - 1)]
		used.append(selected.ids.duplicate())
		for package: int in selected.shared_packages:
			if not used_packages.has(package): used_packages.append(package)
		var owned: Array = [_descriptors[selected.ids[0]], _descriptors[selected.ids[1]]]
		var related_traits: Array[String] = []
		var trait_relations: Dictionary = {}
		for id: String in _traits:
			var relation := Synergy.compare(Synergy.describe_trait(id, "RECRUIT"), context + owned)
			trait_relations[id] = relation
			if relation.is_complement: related_traits.append(id)
		var trait_choices: Array[String] = related_traits if not related_traits.is_empty() else _traits
		var trait_id: String = trait_choices[rng.randi_range(0, trait_choices.size() - 1)]
		var member := Member.create_for_setup("CANDIDATE", templates[slot], _string_ids(selected.ids), trait_id)
		if not dog.is_empty(): member = Member.create_from_persistent("CANDIDATE", dog, _string_ids(selected.ids), trait_id)
		var candidate := Candidate.new()
		candidate.persistent_dog = dog.duplicate(true)
		candidate.candidate_id = "%s_G%d_C%d" % [node_id, generation_count, slot]
		candidate.template_id = member.template_id
		candidate.display_name = member.display_name
		candidate.stats_snapshot = member.stats_snapshot.duplicate(true)
		candidate.active_skill_ids.assign(selected.ids)
		candidate.trait_id = trait_id
		candidate.recruit_seed = recruit_seed
		var cross: Array = cross_by_skill[selected.ids[0]].duplicate(true)
		cross.append_array(cross_by_skill[selected.ids[1]])
		candidate.synergy_tags.assign(selected.internal_tags)
		for pair: Dictionary in cross:
			for tag: int in pair.tags:
				if not candidate.synergy_tags.has(tag): candidate.synergy_tags.append(tag)
		candidate.synergy_tags.sort()
		candidate.build_diagnostics = {"requested_role": requested, "selected_role": selected_role,
			"internal_pairs": selected.internal_pairs.duplicate(true), "cross_member_pairs": cross,
			"shared_packages": selected.shared_packages.duplicate(), "trait_pairs": trait_relations[trait_id].matching_pairs.duplicate(true)}
		if not dog.is_empty(): candidate.build_diagnostics["stat_fit"] = _stat_fit(selected.ids, dog.base_stats)
		candidate.build_description = _description(candidate)
		plan.candidates.append(candidate.export_data())
	return plan


func _description(candidate: RefCounted) -> String:
	var diagnostics: Dictionary = candidate.build_diagnostics
	var labels := PackedStringArray()
	var described_tags: Array[int] = []
	var pairs: Array = diagnostics.cross_member_pairs if diagnostics.selected_role == "TEAM" else diagnostics.internal_pairs
	for pair: Dictionary in pairs:
		for tag: int in pair.tags:
			if not described_tags.has(tag): described_tags.append(tag)
	for tag: int in described_tags.slice(0, 2): labels.append(Tags.display_name(tag))
	if diagnostics.selected_role == "TEAM" and not diagnostics.cross_member_pairs.is_empty(): return "可与现有队友围绕%s配合。" % "、".join(labels)
	if diagnostics.selected_role == "INTERNAL" and not diagnostics.internal_pairs.is_empty(): return "两个技能围绕%s形成配合。" % "、".join(labels)
	if not diagnostics.shared_packages.is_empty(): return "尝试%s主题的技能组合。" % Packages.display_name(diagnostics.shared_packages[0])
	return "提供一种不同的技能组合。"


static func _string_ids(values: Array) -> Array[String]:
	var ids: Array[String] = []
	ids.assign(values)
	return ids


static func _shuffle(values: Array, rng: RandomNumberGenerator) -> void:
	for index: int in range(values.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var value: Variant = values[index]
		values[index] = values[other]
		values[other] = value


static func _stat_fit(ids: Array, stats: Dictionary) -> float:
	var score := 0.0
	var terms := 0
	var stat_keys: Array[String] = ["", "max_hp", "attack_power", "agility", "spell_power", "composure"]
	var maxima: Array[float] = [1.0, 16.0, 6.0, 8.0, 8.0, 8.0]
	for id: String in ids:
		var skill: Resource = Skills.get_skill(id)
		for effect: Resource in skill.effects:
			for term: Resource in effect.scaling_terms:
				if int(term.stat_type) < 1 or int(term.stat_type) >= stat_keys.size() or float(term.coefficient) <= 0.0: continue
				score += float(stats[stat_keys[term.stat_type]]) / maxima[term.stat_type]
				terms += 1
	return score / float(terms) if terms > 0 else 0.5
